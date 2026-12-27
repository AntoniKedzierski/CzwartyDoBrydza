namespace Cdb.Engine;

/// <summary>
/// The engine of one process: created once from the configuration and shared by everyone. It owns the double dummy solvers, so
/// their number and memory are bounded here however many tables are in play.
/// </summary>
public interface IEngineHost : IDisposable {

    /// <summary>Reads a system from JSON and links it. Costly for a big system, so load once and share the result.</summary>
    IBiddingSystem LoadSystem(string json);

    IBiddingEngine CreateEngine(IBiddingSystem system);

    /// <summary>Whether the auction is over, what may be said next and what contract it stands at.</summary>
    AuctionStatus DescribeAuction(Auction auction);

    /// <summary>Random deals, the dealer going round the table from North. A seed gives the deals the web and mobile clients give for it.</summary>
    IReadOnlyList<Deal> GenerateDeals(int count, string? seed = null);

    HandSummary DescribeHand(Hand hand);

    /// <summary>Strength of the declaring side as its contract counts it.</summary>
    PairStrength DescribePair(Deal deal, Contract contract);

    /// <summary>Points to the declaring side at duplicate, negative when the contract goes down.</summary>
    int Score(Contract contract, int tricks, bool vulnerable);

    /// <summary>A difference in points on the scale of team matches, with the sign it had. The old engine does not have it.</summary>
    int Imps(int difference) => throw new NotSupportedException();

    /// <summary>Whether deals can be solved here. The first call loads the library.</summary>
    SolverStatus DescribeSolver();

    /// <summary>
    /// Tricks of every seat in every denomination. Deals wait their turn in one queue. Cancelling frees the caller at once: a deal
    /// still waiting is dropped, one already being solved runs to its end unheard.
    /// </summary>
    Task<TrickTable> SolveAsync(Deal deal, CancellationToken cancellationToken = default);

    /// <summary>
    /// Reads par and the best of each pair out of a solved table, and with a contract also what the auction cost. Quick, so a table
    /// may be kept and read again for another dealer or vulnerability.
    /// </summary>
    DealAnalysis Analyse(TrickTable table, PlayerPosition dealer, Vulnerability vulnerability, Contract? contract = null);
}
