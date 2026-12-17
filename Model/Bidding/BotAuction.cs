using Model.Bidding.AI;
using Model.Bidding.AI.Engine;
using Model.Enums;

namespace Model.Bidding;

/// <summary>An auction bid out by four bots. <paramref name="Error"/> is set when the engine could not finish it.</summary>
public sealed record BotAuctionResult(Auction Auction, Player[] Players, string? Error) {

    public Contract? Contract() {
        return Error == null ? Auction.GetContract(Players) : null;
    }
}

/// <summary>Bids a deal out with the engine in every seat.</summary>
public static class BotAuction {

    /// <summary>Hard stop for pathological auctions, so a broken system tree cannot hang the caller.</summary>
    public const int MaxBids = 60;

    public const string TooLongError = "The auction did not finish within the allowed number of bids.";


    public static BotAuctionResult Run(BiddingSystem system, IReadOnlyDictionary<PlayerPosition, Hand> hands, PlayerPosition dealer, int dealIndex = 0) {
        var auction = new Auction();
        var players = SeatBots(system, hands, auction, dealIndex);

        auction.Start(dealer);

        string? error = null;
        try {
            while (!auction.IsCompleted()) {
                if (auction.AuctionHistory.Count >= MaxBids) {
                    error = TooLongError;
                    break;
                }

                auction.Submit(players[(int)auction.CurrentBidder].MakeBid());
            }
        }
        catch (Exception exception) {
            error = exception.Message;
        }

        return new BotAuctionResult(auction, players, error);
    }


    /// <summary>Four engine players around <paramref name="auction"/>, indexed by seat. The auction is not started.</summary>
    public static Player[] SeatBots(BiddingSystem system, IReadOnlyDictionary<PlayerPosition, Hand> hands, Auction auction, int dealIndex) {
        var players = new Player[4];

        foreach (var position in Enum.GetValues<PlayerPosition>()) {
            players[(int)position] = new Player("bot", position, new BidEngine(hands[position], auction, position, system, dealIndex));
            players[(int)position].GiveHand(hands[position]);
        }

        return players;
    }
}
