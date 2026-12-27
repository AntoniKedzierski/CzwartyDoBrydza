namespace Cdb.Engine;

/// <summary>
/// Bids with one system. It remembers nothing between calls: everything it needs is in the hand and the auction it is given, so
/// it is cheap to create and may be shared between threads.
/// </summary>
public interface IBiddingEngine {

    /// <summary>An auction this long has gone wrong, and gets no further calls.</summary>
    public const int MaxCalls = 60;

    IBiddingSystem System { get; }

    /// <summary>
    /// What the seat on turn should say holding this hand. Its earlier calls are taken as they were made, whether the engine
    /// would have made them or not, which is also what makes this the hint for a person.
    /// </summary>
    /// <exception cref="EngineException"><see cref="EngineError.BiddingFailed"/> when the system leads the engine nowhere.</exception>
    CallDecision NextCall(Hand hand, Auction auction);

    BiddingResult BidOut(Deal deal);

    /// <summary>
    /// Deals what was asked for, null when no such deal turned up. A convention or a defence is found by bidding deals out until one
    /// fits, which may take seconds.
    /// </summary>
    /// <exception cref="EngineException"><see cref="EngineError.InvalidRequest"/> when the system does not have what is to be practised.</exception>
    PracticeDeal? DealForPractice(PracticeRequest request);

    /// <summary>What the last call of the auction means.</summary>
    CallMeaning Explain(Auction auction);

    /// <summary>Whether the last call of the auction was wrong for the hand it was made with. Only bids are judged, null is no objection.</summary>
    CallWarning? Check(Hand hand, Auction auction);

    /// <summary>What the left opponent of the declarer leads from this hand, by rules a partner can read. The old engine does not have it.</summary>
    /// <exception cref="EngineException"><see cref="EngineError.InvalidAuction"/> when the auction is not over, or everybody passed.</exception>
    Card OpeningLead(Hand hand, Auction auction) => throw new NotSupportedException();
}
