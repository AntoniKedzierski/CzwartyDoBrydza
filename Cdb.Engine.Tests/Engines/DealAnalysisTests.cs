using Cdb.Engine;
using Model.Dealing;
using Model.DoubleDummy;
using Model.Helpers;
using Model.Scoring;
using Domain = Model.Enums;

namespace Cdb.EngineTests.Engines;

public abstract class DealAnalysisTests(Func<SolverOptions, IEngineHost> open) {

    [Fact]
    public async Task Says_everything_model_says_about_a_deal() {
        using var host = open(new SolverOptions());
        using var solver = new DoubleDummySolver(new DoubleDummyOptions());

        foreach (var deal in host.GenerateDeals(3, "analysis")) {
            var table = await host.SolveAsync(deal);

            foreach (var vulnerability in Enum.GetValues<Vulnerability>()) {
                var expected = solver.Analyse(table.ToModel(), (Domain.PlayerPosition)deal.Dealer, (Domain.Vulnerability)vulnerability);
                Compare(expected, host.Analyse(table, deal.Dealer, vulnerability), null);

                foreach (var contract in new Contract[] {
                    new(PlayerPosition.South, 4, BidColor.Spades, false, false),
                    new(PlayerPosition.East, 3, BidColor.NoTrump, true, false),
                    new(PlayerPosition.West, 1, BidColor.Clubs, false, true)
                }) {
                    Compare(expected, host.Analyse(table, deal.Dealer, vulnerability, contract), contract);
                }
            }
        }
    }


    [Fact]
    public void Describes_hands_and_pairs_like_model() {
        using var host = open(new SolverOptions { Enabled = false });

        foreach (var deal in host.GenerateDeals(50, "strength")) {
            var hand = deal.North.ToModel();
            Assert.Equal(new HandSummary(hand.Points, hand.PointsNt, hand.SpadesCount, hand.HeartsCount, hand.DiamondsCount, hand.ClubsCount), host.DescribeHand(deal.North));

            foreach (var color in TrickTable.Denominations) {
                var contract = new Contract(PlayerPosition.West, 2, color, false, false);
                var (points, trumps) = contract.ToModel().PairStrength(deal.ToModel());
                Assert.Equal(new PairStrength(points, trumps), host.DescribePair(deal, contract));
            }
        }
    }


    [Theory]
    [InlineData(false, false, 10, false, 420)]
    [InlineData(false, false, 10, true, 620)]
    [InlineData(true, false, 8, false, -300)]
    [InlineData(true, true, 8, true, -1000)]
    public void Scores_a_contract(bool doubled, bool redoubled, int tricks, bool vulnerable, int expected) {
        using var host = open(new SolverOptions { Enabled = false });
        Assert.Equal(expected, host.Score(new Contract(PlayerPosition.North, 4, BidColor.Spades, doubled, redoubled), tricks, vulnerable));
    }


    [Fact]
    public void Board_conditions_go_round_by_four() {
        for (var index = 0; index < 20; index++) {
            Assert.Equal((int)BoardHelper.VulnerabilityOf(index), (int)Board.VulnerabilityOf(index));
            Assert.Equal((int)DealGenerator.Generate(index + 1, "x")[index].Dealer, (int)Board.DealerOf(index));
        }
    }


    private static void Compare(DoubleDummyAnalysis expected, DealAnalysis actual, Contract? contract) {
        var declarer = (Domain.PlayerPosition?)contract?.Declarer;
        var color = (Domain.BidColor)(contract?.Color ?? BidColor.NoColor);
        var doubling = contract?.ToDoubling() ?? Doubling.None;
        var level = contract?.Level ?? 0;

        Assert.Equal((int)expected.Dealer, (int)actual.Dealer);
        Assert.Equal((int)expected.Vulnerability, (int)actual.Vulnerability);
        Assert.Equal((expected.ParScore, (int?)expected.ParPair), (actual.ParScore, (int?)actual.ParPair));
        Assert.Equal(expected.Cells(declarer, level, color).Select(cell => ((int)cell.Declarer, (int)cell.Denomination, cell.Tricks, cell.Level, cell.Down)),
            actual.Cells.Select(cell => ((int)cell.Declarer, (int)cell.Color, cell.Tricks, cell.Level, cell.Down)));

        Assert.NotEmpty(actual.ParContracts);
        Assert.Equal(expected.ParContracts.Select(Par), actual.ParContracts.Select(ParOf));
        Assert.Equal(Par(expected.BestContract!), ParOf(actual.BestPar!));
        Assert.Equal(Best(expected.Best(Domain.Pair.NorthSouth)!), BestOf(actual.BestNorthSouth!));
        Assert.Equal(Best(expected.Best(Domain.Pair.EastWest)!), BestOf(actual.BestEastWest!));

        if (contract == null) {
            Assert.Null(actual.Played);
            Assert.Null(actual.DifferenceNorthSouth);
            Assert.Null(actual.DifferenceEastWest);
            return;
        }

        var played = expected.Played(declarer!.Value, level, color, doubling);
        Assert.Equal(((int)played.Pair, (int)played.Declarer, played.Level, (int)played.Color, played.Tricks, played.Down, played.Score),
            ((int)actual.Played!.Pair, (int)actual.Played.Declarer, actual.Played.Level, (int)actual.Played.Color, actual.Played.Tricks, actual.Played.Down, actual.Played.Score));

        foreach (var (pair, difference) in new[] { (Domain.Pair.NorthSouth, actual.DifferenceNorthSouth), (Domain.Pair.EastWest, actual.DifferenceEastWest) }) {
            var wanted = expected.Difference(pair, declarer, level, color, doubling);
            Assert.Equal((int?)wanted?.Pair, (int?)difference?.Pair);
            Assert.Equal((wanted?.Points, (int?)wanted?.Reason), (difference?.Points, (int?)difference?.Reason));
        }
    }


    private static object Par(Model.DoubleDummy.ParContract par) => ((int)par.Pair, (int?)par.Declarer, par.Level, (int)par.Color, par.Tricks, par.OverTricks, par.UnderTricks, (par.IsSacrifice, par.Label));

    private static object ParOf(Cdb.Engine.ParContract par) => ((int)par.Pair, (int?)par.Declarer, par.Level, (int)par.Color, par.Tricks, par.OverTricks, par.UnderTricks, (par.IsSacrifice, par.Label));

    private static object Best(Model.DoubleDummy.PairBest best) => ((int)best.Pair, (int)best.Declarer, best.Level, (int)best.Color, best.Tricks, best.Score, best.IsSacrifice, (best.IsDefence, best.Label));

    private static object BestOf(Cdb.Engine.PairBest best) => ((int)best.Pair, (int)best.Declarer, best.Level, (int)best.Color, best.Tricks, best.Score, best.IsSacrifice, (best.IsDefence, best.Label));
}
