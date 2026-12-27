using Model.Bidding;
using Model.Bidding.AI.Engine;
using Model.Bidding.Bids;
using Domain = Model.Enums;

namespace Cdb.Engine;

internal sealed class BiddingEngine : IBiddingEngine {

    private readonly LoadedSystem _system;

    public IBiddingSystem System => _system;


    public BiddingEngine(LoadedSystem system) {
        _system = system;
    }


    public CallDecision NextCall(Hand hand, Auction auction) {
        var model = auction.ToModel();
        if (model.IsCompleted()) {
            throw new EngineException(EngineError.InvalidAuction, "The auction is already over.");
        }

        if (auction.Calls.Count >= IBiddingEngine.MaxCalls) {
            throw new EngineException(EngineError.BiddingFailed, BotAuction.TooLongError);
        }

        try {
            return Replay(hand, auction).Get().ToDecision();
        }
        catch (Exception exception) when (exception is not EngineException) {
            throw new EngineException(EngineError.BiddingFailed, exception.Message, exception);
        }
    }


    public BiddingResult BidOut(Deal deal) {
        ArgumentNullException.ThrowIfNull(deal);

        var result = BotAuction.Run(_system.Tree, deal.ToModel(), (Domain.PlayerPosition)deal.Dealer);
        return new BiddingResult([.. result.Auction.AuctionHistory.Select(bid => bid.ToDecision())], result.Contract()?.ToContract(), result.Error);
    }


    public PracticeDeal? DealForPractice(PracticeRequest request) {
        ArgumentNullException.ThrowIfNull(request);
        return PracticeDealing.Deal(_system, request);
    }


    public CallMeaning Explain(Auction auction) {
        var (bid, _) = Read(auction);
        return new CallMeaning(bid.IsFromSystem, bid.Explanation!);
    }


    public CallWarning? Check(Hand hand, Auction auction) {
        var (bid, matches) = Read(auction);
        var warning = BidExplainer.Check(bid, matches, hand.ToModel(), null, 0);
        if (warning == null) {
            return null;
        }

        // Asked only when it can still matter: a bid the engine would have made itself is right by definition.
        var advice = Advice(hand, new Auction(auction.Dealer, auction.Calls.SkipLast(1)));
        return advice?.Call == auction.Calls[^1] ? null : new CallWarning(warning.Promised, advice);
    }


    /// <summary>
    /// A fresh engine led through the auction so far. It is asked at every earlier turn of its seat, since that is how it moves
    /// along the tree, and then told what was really said.
    /// </summary>
    private BidEngine Replay(Hand hand, Auction auction) {
        var model = new Model.Bidding.Auction();
        var engine = new BidEngine(hand.ToModel(), model, (Domain.PlayerPosition)auction.Turn, _system.Tree, 0);

        model.Start((Domain.PlayerPosition)auction.Dealer);

        for (var index = 0; index < auction.Calls.Count; index++) {
            var made = auction.Calls[index].ToModel();

            if (auction.SeatOf(index) == auction.Turn) {
                try {
                    engine.Get();
                }
                catch (Exception) {
                    // A turn the engine had no answer for. Someone sat there who did, and the engine takes it from there.
                }

                engine.Observe(made);
            }

            model.Submit(made);
        }

        return engine;
    }


    private CallDecision? Advice(Hand hand, Auction auction) {
        try {
            return NextCall(hand, auction);
        }
        catch (EngineException exception) when (exception.Error == EngineError.BiddingFailed) {
            return null;
        }
    }


    private (Bid Bid, List<BidNode> Matches) Read(Auction auction) {
        if (auction.Calls.Count == 0) {
            throw new EngineException(EngineError.InvalidAuction, "Nobody has said anything yet.");
        }

        var model = auction.ToModel();
        var bid = model.AuctionHistory[^1];
        return (bid, BidExplainer.Explain(_system.Tree, model, (Domain.PlayerPosition)auction.SeatOf(auction.Calls.Count - 1), bid));
    }
}
