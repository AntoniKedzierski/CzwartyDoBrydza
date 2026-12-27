using Model.DoubleDummy;
using Model.Scoring;
using Domain = Model.Enums;

namespace Cdb.Engine;

internal static class AnalysisMapping {

    public static DoubleDummyTable ToModel(this TrickTable table) {
        var tricks = new int[4, DoubleDummyTable.Denominations.Length];

        foreach (var seat in Enum.GetValues<PlayerPosition>()) {
            for (var index = 0; index < DoubleDummyTable.Denominations.Length; index++) {
                tricks[(int)seat, index] = table[seat, (BidColor)DoubleDummyTable.Denominations[index]];
            }
        }

        return new DoubleDummyTable(tricks);
    }


    public static Doubling ToDoubling(this Contract contract) {
        return contract.IsRedoubled ? Doubling.Redoubled : contract.IsDoubled ? Doubling.Doubled : Doubling.None;
    }


    public static DealAnalysis ToContract(this DoubleDummyAnalysis analysis, Contract? contract) {
        var cells = analysis.Cells();
        Model.DoubleDummy.BiddingDifference? northSouth = null;
        Model.DoubleDummy.BiddingDifference? eastWest = null;
        PlayedContract? played = null;

        if (contract != null) {
            var declarer = (Domain.PlayerPosition)contract.Declarer;
            var color = (Domain.BidColor)contract.Color;
            var doubling = contract.ToDoubling();

            cells = analysis.Cells(declarer, contract.Level, color);
            northSouth = analysis.Difference(Domain.Pair.NorthSouth, declarer, contract.Level, color, doubling);
            eastWest = analysis.Difference(Domain.Pair.EastWest, declarer, contract.Level, color, doubling);

            var result = analysis.Played(declarer, contract.Level, color, doubling);
            played = new PlayedContract((Pair)result.Pair, contract.Declarer, result.Level, contract.Color, result.Tricks, result.Down, result.Score);
        }

        return new DealAnalysis(
            (PlayerPosition)analysis.Dealer,
            (Vulnerability)analysis.Vulnerability,
            [.. cells.Select(cell => new TableCell((PlayerPosition)cell.Declarer, (BidColor)cell.Denomination, cell.Tricks, cell.Level, cell.Down))],
            analysis.ParScore,
            (Pair?)analysis.ParPair,
            analysis.BestContract == null ? null : Map(analysis.BestContract),
            [.. analysis.ParContracts.Select(Map)],
            Map(analysis.Best(Domain.Pair.NorthSouth)),
            Map(analysis.Best(Domain.Pair.EastWest)),
            Map(northSouth),
            Map(eastWest),
            played);
    }


    private static ParContract Map(Model.DoubleDummy.ParContract par) {
        return new ParContract((Pair)par.Pair, (PlayerPosition?)par.Declarer, par.Level, (BidColor)par.Color, par.Tricks, par.OverTricks, par.UnderTricks, par.IsSacrifice, par.Label);
    }


    private static PairBest? Map(Model.DoubleDummy.PairBest? best) {
        return best == null
            ? null
            : new PairBest((Pair)best.Pair, (PlayerPosition)best.Declarer, best.Level, (BidColor)best.Color, best.Tricks, best.Score, best.IsSacrifice, best.IsDefence, best.Label);
    }


    private static BiddingDifference? Map(Model.DoubleDummy.BiddingDifference? difference) {
        return difference == null ? null : new BiddingDifference((Pair)difference.Pair, difference.Points, (BiddingMiss)difference.Reason);
    }
}
