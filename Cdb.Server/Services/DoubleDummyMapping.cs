using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>Turns the contract the client asks about into the engine's, and the analysis it gets back into the transport contract.</summary>
internal static class DoubleDummyMapping {

    public static Contract? ToContract(DoubleDummyBid? bid) {
        return bid == null ? null : new Contract(bid.Declarer, bid.Level, bid.Color, bid.IsDoubled, bid.IsRedoubled);
    }


    public static DoubleDummyResponse Map(DealAnalysis analysis) {
        return new DoubleDummyResponse(
            analysis.Dealer,
            analysis.Vulnerability,
            [.. analysis.Cells.Select(cell => new DoubleDummyCell(cell.Declarer, cell.Color, cell.Tricks, cell.Level, cell.Down))],
            analysis.ParScore,
            analysis.ParPair,
            analysis.BestPar == null ? null : Map(analysis.BestPar),
            [.. analysis.ParContracts.Select(Map)],
            Map(analysis.BestNorthSouth),
            Map(analysis.BestEastWest),
            Map(analysis.DifferenceNorthSouth),
            Map(analysis.DifferenceEastWest),
            Map(analysis.Played));
    }


    private static DoubleDummyContract Map(ParContract par) {
        return new DoubleDummyContract(par.Pair, par.Declarer, par.Level, par.Color, par.Tricks, par.OverTricks, par.UnderTricks, par.IsSacrifice, par.Label);
    }


    private static DoubleDummyBestContract? Map(PairBest? best) {
        return best == null
            ? null
            : new DoubleDummyBestContract(best.Pair, best.Declarer, best.Level, best.Color, best.Tricks, best.Score, best.IsSacrifice, best.IsDefence, best.Label);
    }


    private static DoubleDummyDifference? Map(BiddingDifference? difference) {
        return difference == null ? null : new DoubleDummyDifference(difference.Pair, difference.Points, difference.Reason);
    }


    /// <summary>
    /// The auction's own contract, solved. Sent alongside the difference it feeds into, because "you are four hundred out"
    /// is a much easier number to accept once the two hundred of it that came from going down is named separately.
    /// </summary>
    private static DoubleDummyPlayed? Map(PlayedContract? played) {
        return played == null ? null : new DoubleDummyPlayed(played.Pair, played.Declarer, played.Level, played.Color, played.Tricks, played.Down, played.Score);
    }
}
