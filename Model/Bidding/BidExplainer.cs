using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Enums;

namespace Model.Bidding;

/// <summary>
/// A bid a human made that cannot be true of the hand he is holding. <paramref name="Promised"/> is what the system says that bid
/// shows - null when the system does not have the bid at that point at all - and <paramref name="Suggested"/> is what the engine
/// would have said in his seat.
/// </summary>
public sealed record BidWarning(int BidIndex, Bid Bid, string? Promised, Bid? Suggested, string? SuggestedMeaning);

/// <summary>Reads a bid a human made against the system: what it means, and whether the hand behind it could make it.</summary>
public static class BidExplainer {

    /// <summary>
    /// Says what a human bid means by finding it in the system tree, walking the pair own sequence down from the openings
    /// (or, when the pair did not open, from the defences). Nothing found means the bid is not in the system at this point.
    /// The bid has to be in the auction already: what it means follows from the sequence it belongs to.
    /// </summary>
    /// <returns>The nodes the bid landed on, which is also what says whether the hand could hold it.</returns>
    public static List<BidNode> Explain(BiddingSystem system, Auction auction, PlayerPosition player, Bid bid) {
        if (bid.Type == BidType.Pass) {
            bid.Explanation = "Pas.";
            return [];
        }

        var sequence = auction.GetPlayersSequence(player, out _).Where(entry => entry.Type != BidType.Pass).ToList();
        var matches = system.GetSequenceHeads(sequence);

        bid.IsFromSystem = matches.Count > 0;
        bid.Explanation = matches.Count == 0
            ? "Odzywka spoza systemu - drzewo nie przewiduje jej w tym miejscu licytacji."
            : string.Join("  ·  ", matches.Select(DescribeNode).Distinct());

        return matches;
    }


    /// <summary>
    /// Whether the bid the human just made was the wrong thing to say holding this hand. It was when the system has the bid
    /// here but under conditions the hand does not meet, or does not have it at all and the engine would have said something
    /// else. A bid the engine itself would have made is right by definition: the tree simply left room for a natural call.
    /// </summary>
    /// <remarks>
    /// Only a suit or no-trump bid is judged. A pass, a double and a redouble say nothing about points or shape on their own,
    /// so there is no promise to hold them to.
    /// </remarks>
    public static BidWarning? Check(Bid bid, List<BidNode> matches, Hand hand, Bid? advice, int bidIndex) {
        if (bid.Type != BidType.Submit || matches.Any(node => node.Matches(hand)) || AuctionRules.Same(bid, advice)) {
            return null;
        }

        return new BidWarning(bidIndex, bid, matches.Count == 0 ? null : bid.Explanation, advice, advice?.Explanation);
    }


    /// <summary>What a bid of the system shows: its condition and convention, or its description when it has neither.</summary>
    public static string DescribeNode(BidNode node) {
        var parts = new List<string>();

        if (!string.IsNullOrWhiteSpace(node.Condition)) {
            parts.Add(node.Condition.Trim());
        }

        if (!string.IsNullOrWhiteSpace(node.Convention)) {
            parts.Add($"⟨{node.Convention.Trim()}⟩");
        }

        if (parts.Count == 0 && !string.IsNullOrWhiteSpace(node.Description)) {
            parts.Add(node.Description.Trim());
        }

        return parts.Count == 0 ? "Odzywka z systemu, bez opisu." : string.Join(" ", parts);
    }
}
