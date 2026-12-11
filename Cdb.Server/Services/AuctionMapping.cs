using Model;
using Model.Bidding;
using Model.Bidding.Bids;
using Model.Enums;
using Model.Helpers;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Turns what the engine works with - hands, auctions, contracts - into the transport contracts. Shared by the batch simulator
/// and the practice table, so an auction looks exactly the same to the client whoever was sitting at it.
/// </summary>
internal static class AuctionMapping {

    public static SimulationContract PassedOut() {
        return new SimulationContract(true, null, null, BidColor.NoColor, false, false, "Pass out", null, null);
    }


    public static IReadOnlyList<SimulationHand> MapHands(IReadOnlyDictionary<PlayerPosition, Hand> hands) {
        return Enum.GetValues<PlayerPosition>().Select(position => MapHand(position, hands[position])).ToList();
    }


    public static SimulationHand MapHand(PlayerPosition position, Hand hand) {
        return new SimulationHand(
            position,
            hand.Cards.Select(card => new SimulationCard(card.Value, card.Color, card.ToString())).ToList(),
            hand.Points,
            hand.PointsNt,
            hand.SpadesCount,
            hand.HeartsCount,
            hand.DiamondsCount,
            hand.ClubsCount);
    }


    public static IReadOnlyList<SimulationBid> MapBidding(Auction auction) {
        var bids = new List<SimulationBid>(auction.AuctionHistory.Count);

        for (var i = 0; i < auction.AuctionHistory.Count; i++) {
            var bid = auction.AuctionHistory[i];

            // The engine hands back the system's own node for a system bid. A natural bid is a node made up on the spot, with an
            // identity of its own and no convention, so it is given neither - nothing in the system could be matched against it.
            var node = bid is BidNode { IsFromSystem: true } systemNode ? systemNode : null;

            // A name left blank in the editor is no convention at all.
            var convention = string.IsNullOrWhiteSpace(node?.Convention) ? null : node.Convention;

            bids.Add(new SimulationBid(i, auction.GetBidder(i), bid.Type, bid.Color, bid.Value, bid.IsFromSystem, bid.ToString(), bid.Explanation, node?.NodeId, convention));
        }

        return bids;
    }


    public static SimulationContract MapContract(Auction auction, Player[] players, IReadOnlyDictionary<PlayerPosition, Hand> hands) {
        var contract = auction.GetContract(players);
        if (contract.Passed) {
            return PassedOut();
        }

        var (pairPoints, trumpCount) = contract.PairStrength(hands);
        return new SimulationContract(false, contract.Player, contract.Value, contract.Color, contract.IsDoubled, contract.IsRedoubled, contract.Label(), pairPoints, trumpCount);
    }


    public static PracticeBidLabel Label(Bid bid) {
        return new PracticeBidLabel(bid.Type, bid.Color, bid.Value, bid.ToString());
    }


    public static PracticeLegalBids Map(LegalBids legal) {
        return new PracticeLegalBids(legal.MinimumLevel, legal.CanDouble, legal.CanRedouble);
    }


    public static PracticeWarning Map(BidWarning warning) {
        return new PracticeWarning(
            warning.BidIndex,
            Label(warning.Bid),
            warning.Promised,
            warning.Suggested == null ? null : Label(warning.Suggested),
            warning.SuggestedMeaning);
    }
}
