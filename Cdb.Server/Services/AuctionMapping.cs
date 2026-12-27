using Cdb.Engine;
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


    public static IReadOnlyList<SimulationHand> MapHands(IEngineHost host, Deal deal) {
        return [.. Enum.GetValues<PlayerPosition>().Select(seat => MapHand(host, seat, deal[seat]))];
    }


    public static SimulationHand MapHand(IEngineHost host, PlayerPosition position, Hand hand) {
        var summary = host.DescribeHand(hand);

        return new SimulationHand(
            position,
            [.. hand.Cards.Select(card => new SimulationCard(card.Value, card.Color, card.ToString()))],
            summary.Points,
            summary.PointsNt,
            summary.Spades,
            summary.Hearts,
            summary.Diamonds,
            summary.Clubs);
    }


    /// <summary>A call the engine made.</summary>
    public static SimulationBid MapBid(int index, PlayerPosition bidder, CallDecision decision) {
        var call = decision.Call;
        return new SimulationBid(index, bidder, call.Type, call.Color, call.Level, decision.IsFromSystem, call.ToString(), decision.Explanation, decision.NodeId, decision.Convention);
    }


    /// <summary>A call a person made. It carries no bid of the system: what it means is only how the system reads it.</summary>
    public static SimulationBid MapBid(int index, PlayerPosition bidder, Call call, CallMeaning meaning) {
        return new SimulationBid(index, bidder, call.Type, call.Color, call.Level, meaning.IsFromSystem, call.ToString(), meaning.Explanation);
    }


    public static SimulationContract MapContract(IEngineHost host, Deal deal, Contract? contract) {
        if (contract == null) {
            return PassedOut();
        }

        var strength = host.DescribePair(deal, contract);
        return new SimulationContract(false, contract.Declarer, contract.Level, contract.Color, contract.IsDoubled, contract.IsRedoubled, contract.ToString(), strength.Points, strength.Trumps);
    }


    public static PracticeHint MapHint(CallDecision? advice) {
        return advice == null ? new PracticeHint(null, null) : new PracticeHint(Label(advice.Call), advice.Explanation);
    }


    public static PracticeLegalBids Map(LegalCalls legal) {
        return new PracticeLegalBids(legal.MinimumLevel, legal.CanDouble, legal.CanRedouble);
    }


    public static PracticeWarning Map(int index, Call call, CallWarning warning) {
        return new PracticeWarning(index, Label(call), warning.Promised, warning.Suggested == null ? null : Label(warning.Suggested.Call), warning.Suggested?.Explanation);
    }


    private static PracticeBidLabel Label(Call call) {
        return new PracticeBidLabel(call.Type, call.Color, call.Level, call.ToString());
    }
}
