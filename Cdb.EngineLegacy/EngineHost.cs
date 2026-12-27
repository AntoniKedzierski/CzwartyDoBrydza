using Model.Bidding;
using Model.Dealing;
using Model.DoubleDummy;
using Model.DoubleDummy.Dds;
using Model.Scoring;
using Domain = Model.Enums;

namespace Cdb.Engine;

public sealed class EngineHost : IEngineHost {

    private readonly DoubleDummySolver _solver;

    /// <summary>A solver is only ever used by a worker, so there are never more solvers than workers.</summary>
    private readonly WorkQueue _queue;


    public EngineHost(SolverOptions? options = null) {
        options ??= new SolverOptions();

        var solver = new DoubleDummyOptions {
            Enabled = options.Enabled,
            MaxConcurrency = options.MaxConcurrency,
            LargeTranspositionTable = options.LargeTranspositionTable,
            TranspositionTableMb = options.TranspositionTableMb,
            MaximumTranspositionTableMb = options.MaximumTranspositionTableMb
        };

        _solver = new DoubleDummySolver(solver);
        _queue = new WorkQueue(solver.ResolveConcurrency(), "DDS");
    }


    public IBiddingSystem LoadSystem(string json) {
        ArgumentNullException.ThrowIfNull(json);
        return LoadedSystem.Load(json);
    }


    public IBiddingEngine CreateEngine(IBiddingSystem system) {
        return new BiddingEngine(system as LoadedSystem ?? throw new ArgumentException("The system was not loaded by this engine.", nameof(system)));
    }


    public AuctionStatus DescribeAuction(Auction auction) {
        ArgumentNullException.ThrowIfNull(auction);

        var model = auction.ToModel();
        var legal = AuctionRules.Describe(model);

        return new AuctionStatus(
            model.IsCompleted(),
            new LegalCalls(legal.MinimumLevel.ToDictionary(entry => (BidColor)entry.Key, entry => entry.Value), legal.CanDouble, legal.CanRedouble),
            model.GetContract([]).ToContract());
    }


    public IReadOnlyList<Deal> GenerateDeals(int count, string? seed = null) {
        return [.. DealGenerator.Generate(count, seed).Select(deal => deal.Hands.ToContract(deal.Dealer))];
    }


    public HandSummary DescribeHand(Hand hand) {
        var model = hand.ToModel();
        return new HandSummary(model.Points, model.PointsNt, model.SpadesCount, model.HeartsCount, model.DiamondsCount, model.ClubsCount);
    }


    public PairStrength DescribePair(Deal deal, Contract contract) {
        var (points, trumps) = contract.ToModel().PairStrength(deal.ToModel());
        return new PairStrength(points, trumps);
    }


    public int Score(Contract contract, int tricks, bool vulnerable) {
        return BridgeScoring.Score(contract.Level, (Domain.BidColor)contract.Color, tricks, vulnerable, contract.ToDoubling());
    }


    public SolverStatus DescribeSolver() {
        if (_solver.UnavailableReason is string reason) {
            return new SolverStatus(false, reason);
        }

        var library = _solver.Library();
        return new SolverStatus(true, null, library.Version, library.Platform, library.Bits, library.Cores, library.Details);
    }


    public Task<TrickTable> SolveAsync(Deal deal, CancellationToken cancellationToken = default) {
        ArgumentNullException.ThrowIfNull(deal);
        return _queue.Run(() => Solve(deal), cancellationToken);
    }


    public DealAnalysis Analyse(TrickTable table, PlayerPosition dealer, Vulnerability vulnerability, Contract? contract = null) {
        ArgumentNullException.ThrowIfNull(table);
        return Solver(() => _solver.Analyse(table.ToModel(), (Domain.PlayerPosition)dealer, (Domain.Vulnerability)vulnerability).ToContract(contract));
    }


    public void Dispose() {
        // The queue first: it waits for the solvers in use, which must not be freed under a running call.
        _queue.Dispose();
        _solver.Dispose();
    }


    private TrickTable Solve(Deal deal) {
        return Solver(() => {
            var table = _solver.Solve(deal.ToModel());
            return new TrickTable((seat, color) => table.Tricks((Domain.PlayerPosition)seat, (Domain.BidColor)color));
        });
    }


    private T Solver<T>(Func<T> call) {
        if (_solver.UnavailableReason is string reason) {
            throw new EngineException(EngineError.SolverUnavailable, reason);
        }

        try {
            return call();
        }
        catch (Exception exception) when (exception is DdsException or InvalidOperationException) {
            throw new EngineException(EngineError.SolverFailed, exception.Message, exception);
        }
    }
}
