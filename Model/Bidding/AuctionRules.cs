using Model.Bidding.Bids;
using Model.Enums;

namespace Model.Bidding;

/// <summary>
/// What the bidding box may offer right now. <paramref name="MinimumLevel"/> gives, for every denomination, the lowest level
/// still available in it; a level of 8 means the auction has climbed past that denomination altogether.
/// </summary>
public sealed record LegalBids(IReadOnlyDictionary<BidColor, int> MinimumLevel, bool CanDouble, bool CanRedouble);

/// <summary>
/// The laws of the auction as they apply to a human: which bids may be made now.
/// </summary>
/// <remarks>
/// Deliberately stricter than <see cref="Bid.IsBidLegal"/>, which the engine uses: that one lets a player double his own
/// partner and lets a redouble open the auction, and then walks off the end of an empty history working out what comes next.
/// Everything allowed here is allowed there too, so the auction never refuses a bid this class has offered.
/// </remarks>
public static class AuctionRules {

    private static readonly BidColor[] Denominations = [BidColor.Clubs, BidColor.Diamonds, BidColor.Hearts, BidColor.Spades, BidColor.NoTrump];


    public static LegalBids Describe(Auction auction) {
        return new LegalBids(
            Denominations.ToDictionary(color => color, color => auction.GetLowestLegalValue(color)),
            CanDouble(auction),
            CanRedouble(auction));
    }


    public static bool IsLegal(Auction auction, Bid bid) {
        return bid.Type switch {
            BidType.Pass => true,
            BidType.Double => CanDouble(auction),
            BidType.Redouble => CanRedouble(auction),
            BidType.Submit => bid.Value >= auction.GetLowestLegalValue(bid.Color) && bid.Value <= 7,
            _ => false
        };
    }


    /// <summary>
    /// Whether two bids are the same call. Compared field by field rather than with <c>Bid.Equals</c>, which treats a missing
    /// level as matching any level - fine for looking a bid up in the tree, far too generous for judging one.
    /// </summary>
    public static bool Same(Bid bid, Bid? other) {
        return other != null && bid.Type == other.Type && bid.Color == other.Color && bid.Value == other.Value;
    }


    /// <summary>A contract can be doubled only while it belongs to the opponents, so an answering pass hands the right back.</summary>
    private static bool CanDouble(Auction auction) {
        return LastMeaningful(auction) is (BidType.Submit, true);
    }


    /// <summary>Only the doubled side redoubles, and only while the double still stands.</summary>
    private static bool CanRedouble(Auction auction) {
        return LastMeaningful(auction) is (BidType.Double, true);
    }


    /// <summary>
    /// The last bid that was not a pass, together with whether the player now on turn is on the other side of the table from it.
    /// Seats alternate, so an odd distance means an opponent said it.
    /// </summary>
    private static (BidType Type, bool ByOpponent)? LastMeaningful(Auction auction) {
        for (var i = auction.AuctionHistory.Count - 1; i >= 0; i--) {
            if (auction.AuctionHistory[i].Type == BidType.Pass) {
                continue;
            }

            return (auction.AuctionHistory[i].Type, (auction.AuctionHistory.Count - i) % 2 == 1);
        }

        return null;
    }
}
