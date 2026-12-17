using Model;
using Model.Dealing;
using Model.DoubleDummy;
using Model.Enums;
using Model.Helpers;
using Model.Scoring;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Turns the deal the client sends into hands the solver can take, and the analysis it gets back into the transport
/// contract. The request shape is the simulator's, so anything the client already holds can be sent on as it stands.
/// </summary>
internal static class DoubleDummyMapping {

    /// <summary>
    /// Checks that what arrived is a whole deal. The solver would refuse a broken one too, but with an error code from a
    /// C library rather than something worth putting in front of a player.
    /// </summary>
    public static string? Validate(SimulationDealRequest deal) {
        return DealGenerator.Validate([.. deal.Hands.Select(hand => (hand.Position, (IReadOnlyCollection<Card>)[.. hand.Cards.Select(card => new Card(card.Value, card.Color))]))]);
    }


    public static IReadOnlyDictionary<PlayerPosition, Hand> ToHands(SimulationDealRequest deal) {
        return deal.Hands.ToDictionary(hand => hand.Position, hand => new Hand(hand.Cards.Select(card => new Card(card.Value, card.Color))));
    }


    public static DoubleDummyResponse Map(DoubleDummyAnalysis analysis, DoubleDummyBid? bid) {
        return new DoubleDummyResponse(
            analysis.Dealer,
            analysis.Vulnerability,
            (bid is null ? analysis.Cells() : analysis.Cells(bid.Declarer, bid.Level, bid.Color)).Select(Map).ToList(),
            analysis.ParScore,
            analysis.ParPair,
            analysis.BestContract is null ? null : Map(analysis.BestContract),
            analysis.ParContracts.Select(Map).ToList(),
            Map(analysis.Best(Pair.NorthSouth)),
            Map(analysis.Best(Pair.EastWest)),
            bid is null ? null : Map(analysis.Difference(Pair.NorthSouth, bid.Declarer, bid.Level, bid.Color, ToDoubling(bid))),
            bid is null ? null : Map(analysis.Difference(Pair.EastWest, bid.Declarer, bid.Level, bid.Color, ToDoubling(bid))),
            bid is null ? null : Played(analysis, bid));
    }


    /// <summary>
    /// The auction's own contract, solved. Sent alongside the difference it feeds into, because "you are four hundred out"
    /// is a much easier number to accept once the two hundred of it that came from going down is named separately.
    /// </summary>
    private static DoubleDummyPlayed Played(DoubleDummyAnalysis analysis, DoubleDummyBid bid) {
        var played = analysis.Played(bid.Declarer, bid.Level, bid.Color, ToDoubling(bid));
        return new DoubleDummyPlayed(played.Pair, played.Declarer, played.Level, played.Color, played.Tricks, played.Down, played.Score);
    }


    /// <summary>A doubled contract and a redoubled one score differently enough that the two flags cannot be collapsed.</summary>
    private static Doubling ToDoubling(DoubleDummyBid bid) {
        return bid.IsRedoubled ? Doubling.Redoubled
            : bid.IsDoubled ? Doubling.Doubled
            : Doubling.None;
    }


    private static DoubleDummyCell Map(TableCell cell) {
        return new DoubleDummyCell(cell.Declarer, cell.Denomination, cell.Tricks, cell.Level, cell.Down);
    }


    private static DoubleDummyDifference? Map(BiddingDifference? difference) {
        return difference is null ? null : new DoubleDummyDifference(difference.Pair, difference.Points, difference.Reason);
    }


    private static DoubleDummyBestContract? Map(PairBest? best) {
        return best is null
            ? null
            : new DoubleDummyBestContract(best.Pair, best.Declarer, best.Level, best.Color, best.Tricks, best.Score, best.IsSacrifice, best.IsDefence, best.Label);
    }


    private static DoubleDummyContract Map(ParContract contract) {
        return new DoubleDummyContract(
            contract.Pair,
            contract.Declarer,
            contract.Level,
            contract.Color,
            contract.Tricks,
            contract.OverTricks,
            contract.UnderTricks,
            contract.IsSacrifice,
            contract.Label);
    }
}
