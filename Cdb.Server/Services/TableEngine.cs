using Model;
using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Enums;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>One warning of a replayed auction, along with the seat it was raised against.</summary>
internal sealed record SeatedWarning(PlayerPosition Seat, PracticeWarning Warning);

/// <summary>
/// A replayed auction, stopped at the first human turn that has no bid stored for it. Everything a caller needs to describe the
/// table is here: who is waiting, what the engine would say in that seat, and - once it is over - the finished deal.
/// </summary>
internal sealed record TableReplay(
    Auction Auction,
    Player[] Players,
    IReadOnlyDictionary<PlayerPosition, Hand> Hands,
    IReadOnlyList<SimulationBid> Bidding,
    IReadOnlyList<SeatedWarning> Warnings,
    PlayerPosition? Waiting,
    Bid? Advice,
    PracticeLegalBids Legal,
    bool Finished,
    string? Error) {

    /// <summary>Every warning raised against one seat, which is the only part of them that seat may see.</summary>
    public IReadOnlyList<PracticeWarning> WarningsFor(PlayerPosition seat) {
        return [.. Warnings.Where(entry => entry.Seat == seat).Select(entry => entry.Warning)];
    }
}

/// <summary>
/// Runs an auction in which some seats are played by people and the rest by the engine. The human bids arrive as a flat list in
/// the order they were made: human turns come round in a fixed order, so a queue is enough to put each bid back in its seat.
/// </summary>
/// <remarks>
/// Shared by the solo practice table, which replays the whole auction on every request from the state the client carries, and by
/// the two-player table, which replays it from the session the server holds. Neither keeps the bots bids: the engine is
/// deterministic, so replaying from the deal reproduces them exactly.
/// </remarks>
internal static class TableEngine {

    public static TableReplay Replay(BiddingSystem system, IReadOnlyDictionary<PlayerPosition, Hand> hands, PlayerPosition dealer, IReadOnlyCollection<PlayerPosition> humanSeats, IReadOnlyList<PracticeStoredBid> bids, bool checkBids, int dealIndex) {
        var auction = new Auction();
        var players = BotAuction.SeatBots(system, hands, auction, dealIndex);

        auction.Start(dealer);

        var pending = new Queue<PracticeStoredBid>(bids);
        var warnings = new List<SeatedWarning>();
        PlayerPosition? waiting = null;
        Bid? pendingAdvice = null;
        string? error = null;

        try {
            while (!auction.IsCompleted()) {
                if (auction.AuctionHistory.Count >= BotAuction.MaxBids) {
                    error = BotAuction.TooLongError;
                    break;
                }

                var seat = auction.CurrentBidder;

                if (humanSeats.Contains(seat)) {
                    // Always asked, and asked before the human speaks: the engine reasons from its own bids, so skipping a turn
                    // would leave it out of step with the auction. Whether anyone gets to read the answer is decided elsewhere.
                    var advice = Advice(players[(int)seat]);

                    if (pending.Count == 0) {
                        waiting = seat;
                        pendingAdvice = advice;
                        break;
                    }

                    var bid = ToBid(pending.Dequeue());
                    auction.Submit(bid);

                    // Explained only after it is in the history: what a bid means follows from the sequence it belongs to.
                    var matches = BidExplainer.Explain(system, auction, seat, bid);

                    if (checkBids) {
                        var warning = BidExplainer.Check(bid, matches, hands[seat], advice, auction.AuctionHistory.Count - 1);
                        if (warning != null) {
                            warnings.Add(new SeatedWarning(seat, AuctionMapping.Map(warning)));
                        }
                    }
                }
                else {
                    auction.Submit(players[(int)seat].MakeBid());
                }
            }
        }
        catch (Exception exception) {
            error = exception.Message;
        }

        var finished = error != null || auction.IsCompleted();

        return new TableReplay(
            auction,
            players,
            hands,
            AuctionMapping.MapBidding(auction),
            warnings,
            finished ? null : waiting,
            pendingAdvice,
            AuctionMapping.Map(AuctionRules.Describe(auction)),
            finished,
            error);
    }


    /// <summary>The finished deal in exactly the shape the batch simulator produces, which is what reveals every hand at once.</summary>
    public static SimulationDealResult Result(TableReplay replay, int dealIndex, PlayerPosition dealer) {
        var contract = AuctionMapping.PassedOut();
        var error = replay.Error;

        if (error == null) {
            try {
                contract = AuctionMapping.MapContract(replay.Auction, replay.Players, replay.Hands);
            }
            catch (Exception exception) {
                error = exception.Message;
            }
        }

        return new SimulationDealResult(dealIndex, dealer, AuctionMapping.MapHands(replay.Hands), replay.Bidding, contract, error);
    }


    public static Bid ToBid(PracticeStoredBid bid) {
        return new Bid { Type = bid.Type, Color = bid.Color, Value = bid.Value };
    }


    /// <summary>
    /// What the engine would have said in a human seat, or null when it cannot answer here. Asking it moves its own line of
    /// thought forward, so it must be asked at every turn of that seat rather than only at the interesting ones.
    /// </summary>
    private static Bid? Advice(Player player) {
        try {
            return player.MakeBid();
        }
        catch (Exception) {
            // A system that leads the engine into an illegal bid is a fault of the tree, not something to fail the deal over.
            return null;
        }
    }
}
