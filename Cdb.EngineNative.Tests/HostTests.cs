namespace Cdb.Engine.Native.Tests;

/// <summary>Deals, their strength and their analysis, and the solver answering from threads of its own.</summary>
public class HostTests {

    [Fact]
    public void Seeded_deals_are_the_ones_of_the_clients() {
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        var deals = host.GenerateDeals(2, "Łódź-42");

        Assert.Equal([PlayerPosition.North, PlayerPosition.East], deals.Select(deal => deal.Dealer));
        Assert.Equal("KT964.J5.64.AK63", Recorded.Write(deals[0].North));
        Assert.Equal("K52.A65.T8.AKJ63", Recorded.Write(deals[1].West));

        Assert.Empty(host.GenerateDeals(0));
        Assert.NotEqual(host.GenerateDeals(1)[0], host.GenerateDeals(1)[0]);
    }


    [Fact]
    public void Hands_and_pairs_are_described_as_recorded() {
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });

        Assert.Equal(Recorded.Lines("Strength"), host.GenerateDeals(50, "strength").Select(deal => {
            var hand = host.DescribeHand(deal.North);
            var pairs = TrickTable.Denominations.Select(color => host.DescribePair(deal, new Contract(PlayerPosition.West, 2, color, false, false)));
            return $"{hand.Points} {hand.PointsNt} {hand.Spades} {hand.Hearts} {hand.Diamonds} {hand.Clubs}|{string.Join(' ', pairs.Select(pair => $"{pair.Points}/{pair.Trumps}"))}";
        }));
    }


    [Theory]
    [InlineData(false, false, 10, false, 420)]
    [InlineData(false, false, 10, true, 620)]
    [InlineData(true, false, 8, false, -300)]
    [InlineData(false, true, 8, true, -1000)]
    public void Scores_a_contract(bool doubled, bool redoubled, int tricks, bool vulnerable, int expected) {
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        Assert.Equal(expected, host.Score(new Contract(PlayerPosition.North, 4, BidColor.Spades, doubled, redoubled), tricks, vulnerable));
    }


    [Theory]
    [InlineData(10, 0)]
    [InlineData(-420, -9)]
    [InlineData(4000, 24)]
    public void Turns_points_into_imps(int difference, int expected) {
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        Assert.Equal(expected, host.Imps(difference));
    }


    [Fact]
    public async Task Deals_solved_side_by_side_are_analysed_as_recorded() {
        using var host = new NativeEngineHost(new SolverOptions { MaxConcurrency = 2 });
        var deals = host.GenerateDeals(4, "analysis");
        var tables = await Task.WhenAll(deals.Select(deal => host.SolveAsync(deal)));
        var contracts = new Contract?[] {
            null,
            new(PlayerPosition.South, 4, BidColor.Spades, false, false),
            new(PlayerPosition.East, 3, BidColor.NoTrump, true, false),
            new(PlayerPosition.West, 1, BidColor.Clubs, false, true)
        };

        Assert.Equal(Recorded.Lines("Analysis"),
            from index in Enumerable.Range(0, deals.Count)
            from vulnerability in Enum.GetValues<Vulnerability>()
            from contract in contracts
            select $"{index}|{Describe(host.Analyse(tables[index], deals[index].Dealer, vulnerability, contract))}");
    }


    [Fact]
    public async Task Analysis_works_out_the_rest_from_the_contracts() {
        using var host = new NativeEngineHost();
        var deal = host.GenerateDeals(4, "analysis")[1];
        var analysis = host.Analyse(await host.SolveAsync(deal), deal.Dealer, Vulnerability.Both, new Contract(PlayerPosition.South, 4, BidColor.Spades, false, false));

        Assert.Equal((deal.Dealer, Vulnerability.Both, Pair.EastWest), (analysis.Dealer, analysis.Vulnerability, analysis.ParPair));
        Assert.Equal(new ParContract(Pair.EastWest, null, 3, BidColor.NoTrump, 11, 2, 0, false, "3NT +2"), analysis.BestPar);
        Assert.Equal((true, false), (analysis.BestNorthSouth!.IsDefence, analysis.BestEastWest!.IsDefence));
        Assert.Equal(8, analysis.Played!.Down);
        Assert.Equal(new TableCell(PlayerPosition.East, BidColor.Clubs, 11, 5, 0), analysis.Cells[5]);
        Assert.Null(analysis.Cells[0].Level);
    }


    [Fact]
    public void Describes_the_solver() {
        using var host = new NativeEngineHost();
        var status = host.DescribeSolver();

        Assert.True(status.Available, status.UnavailableReason);
        Assert.Equal(("3.1.1", 64), (status.Version, status.Bits));
        Assert.False(string.IsNullOrEmpty(status.Platform) || string.IsNullOrEmpty(status.Details));
    }


    [Fact]
    public async Task Switched_off_solver_says_so() {
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        var status = host.DescribeSolver();

        Assert.False(status.Available);
        Assert.NotNull(status.UnavailableReason);
        Assert.Equal(EngineError.SolverUnavailable, (await Assert.ThrowsAsync<EngineException>(() => host.SolveAsync(host.GenerateDeals(1)[0]))).Error);
    }


    [Fact]
    public async Task Cancelled_deal_frees_its_caller_and_the_rest_goes_on() {
        using var host = new NativeEngineHost(new SolverOptions { MaxConcurrency = 1 });
        using var cancellation = new CancellationTokenSource();
        var deals = host.GenerateDeals(3, "cancel");

        // The first keeps the only solver busy, so the second is still waiting.
        var first = host.SolveAsync(deals[0]);
        var second = host.SolveAsync(deals[1], cancellation.Token);
        var third = host.SolveAsync(deals[2]);
        cancellation.Cancel();

        var exception = await Assert.ThrowsAnyAsync<OperationCanceledException>(() => second);
        Assert.Equal(cancellation.Token, exception.CancellationToken);
        Assert.NotNull(await first);
        Assert.NotNull(await third);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => host.SolveAsync(deals[1], cancellation.Token));
    }


    [Fact]
    public async Task Disposing_the_host_answers_everybody_who_waits() {
        var host = new NativeEngineHost(new SolverOptions { MaxConcurrency = 1 });
        var deals = host.GenerateDeals(4, "dispose");
        var waiting = deals.Select(deal => host.SolveAsync(deal)).ToArray();
        host.Dispose();
        host.Dispose();

        await Assert.ThrowsAsync<ObjectDisposedException>(() => waiting[^1].WaitAsync(TimeSpan.FromSeconds(20)));
        await Assert.ThrowsAsync<ObjectDisposedException>(() => host.SolveAsync(deals[0]));
        Assert.All(waiting, task => Assert.True(task.IsCompletedSuccessfully || task.Exception?.InnerException is ObjectDisposedException));
    }


    private static string Describe(DealAnalysis analysis) {
        return string.Join('|',
            string.Join(' ', analysis.Cells.Select(cell => cell.Tricks)),
            analysis.Vulnerability,
            analysis.ParScore,
            string.Join(", ", analysis.ParContracts.Select(par => $"{Recorded.Initial<Pair>(par.Pair)} {Recorded.Initial(par.Declarer)} {par.Label}")),
            Best(analysis.BestNorthSouth),
            Best(analysis.BestEastWest),
            analysis.Played is { } played ? $"{Recorded.Initial<Pair>(played.Pair)} {Recorded.Initial<PlayerPosition>(played.Declarer)} {played.Tricks} {played.Score}" : "-",
            Difference(analysis.DifferenceNorthSouth),
            Difference(analysis.DifferenceEastWest),
            string.Join(' ', analysis.Cells.Select(cell => cell.Down?.ToString() ?? "-")));

        static string Best(PairBest? best) => best == null ? "-" : $"{Recorded.Initial<Pair>(best.Pair)} {Recorded.Initial<PlayerPosition>(best.Declarer)} {best.Label} {best.Score}";

        static string Difference(BiddingDifference? difference) => difference == null ? "-" : $"{difference.Points} {difference.Reason}";
    }
}
