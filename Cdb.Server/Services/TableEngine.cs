using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>One warning of a replayed auction, along with the seat it was raised against.</summary>
internal sealed record SeatedWarning(PlayerPosition Seat, PracticeWarning Warning);

/// <summary>
/// A replayed auction, stopped at the first human turn that has no bid stored for it. Everything a caller needs to describe the
/// table is here: who is waiting, what the engine would say in that seat, and - once it is over - the finished deal.
/// </summary>
internal sealed record TableReplay(
    Deal Deal,
    IReadOnlyList<SimulationBid> Bidding,
    IReadOnlyList<SeatedWarning> Warnings,
    PlayerPosition? Waiting,
    CallDecision? Advice,
    AuctionStatus Status,
    string? Error) {

    public bool Finished => Error != null || Status.Completed;


    /// <summary>Every warning raised against one seat, which is the only part of them that seat may see.</summary>
    public IReadOnlyList<PracticeWarning> WarningsFor(PlayerPosition seat) {
        return [.. Warnings.Where(entry => entry.Seat == seat).Select(entry => entry.Warning)];
    }


    /// <summary>Whether a bid may be made now. One that is no call at all, like an eighth level, may not either.</summary>
    public bool Allows(PracticeStoredBid bid) {
        return TableEngine.ToCall(bid) is Call call && Status.Legal.Allows(call);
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

    /// <param name="keepGoing">
    /// For a game, which cannot be given up because of a bot: it passes when it has no answer, or one that people would not be allowed.
    /// </param>
    public static TableReplay Replay(IEngineHost host, IBiddingEngine engine, Deal deal, IReadOnlyCollection<PlayerPosition> humanSeats, IReadOnlyList<PracticeStoredBid> bids, bool checkBids, bool keepGoing = false) {
        var auction = new Auction(deal.Dealer);
        var status = host.DescribeAuction(auction);
        var bidding = new List<SimulationBid>();
        var warnings = new List<SeatedWarning>();
        var pending = new Queue<PracticeStoredBid>(bids);

        while (!status.Completed) {
            var seat = auction.Turn;
            var index = auction.Calls.Count;

            if (humanSeats.Contains(seat) && pending.TryDequeue(out var bid) && index < IBiddingEngine.MaxCalls) {
                if (ToCall(bid) is not Call call || !status.Legal.Allows(call)) {
                    return Stopped("Illegal bid!");
                }

                auction = auction.With(call);
                bidding.Add(AuctionMapping.MapBid(index, seat, call, engine.Explain(auction)));

                if (checkBids && engine.Check(deal[seat], auction) is CallWarning warning) {
                    warnings.Add(new SeatedWarning(seat, AuctionMapping.Map(index, call, warning)));
                }
            }
            else {
                CallDecision? decision = null;
                try {
                    decision = engine.NextCall(deal[seat], auction);
                }
                catch (EngineException exception) when (exception.Error == EngineError.BiddingFailed) {
                    // A bot with no answer ends the deal. A person can bid without the advice, unless the auction has run too long.
                    if (!humanSeats.Contains(seat) && !keepGoing || index >= IBiddingEngine.MaxCalls) {
                        return Stopped(exception.Message);
                    }
                }

                if (humanSeats.Contains(seat)) {
                    return new TableReplay(deal, bidding, warnings, seat, decision, status, null);
                }

                if (keepGoing && (decision == null || !status.Legal.Allows(decision.Call))) {
                    decision = new CallDecision(Call.Pass, null, null, null);
                }

                auction = auction.With(decision!.Call);
                bidding.Add(AuctionMapping.MapBid(index, seat, decision));
            }

            status = host.DescribeAuction(auction);
        }

        return new TableReplay(deal, bidding, warnings, null, null, status, null);

        TableReplay Stopped(string error) => new(deal, bidding, warnings, null, null, status, error);
    }


    /// <summary>The finished deal in exactly the shape the batch simulator produces, which is what reveals every hand at once.</summary>
    public static SimulationDealResult Result(IEngineHost host, TableReplay replay, int dealIndex) {
        var contract = replay.Error == null ? AuctionMapping.MapContract(host, replay.Deal, replay.Status.Contract) : AuctionMapping.PassedOut();
        return new SimulationDealResult(dealIndex, replay.Deal.Dealer, AuctionMapping.MapHands(host, replay.Deal), replay.Bidding, contract, replay.Error);
    }


    /// <summary>Null when there is no such call. The color and level only mean something on a bid, whatever a client sends with a pass.</summary>
    public static Call? ToCall(PracticeStoredBid bid) {
        try {
            return bid.Type == BidType.Submit ? new Call(bid.Type, bid.Color, bid.Value) : new Call(bid.Type);
        }
        catch (EngineException) {
            return null;
        }
    }
}
