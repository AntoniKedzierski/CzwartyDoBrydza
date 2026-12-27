using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;

namespace Cdb.Engine.Native;

/// <summary>The Rust engine. Nothing is decided here: calls are translated to the C ABI and answers back.</summary>
public sealed unsafe class NativeEngineHost : IEngineHost {

    /// <summary>What <c>cdb_analyse</c> lists: ten contracts of par, the best of each pair and the one played.</summary>
    private const int AnalysedContracts = 13;

    private readonly HostHandle _handle;


    public NativeEngineHost(SolverOptions? options = null) {
        options ??= new SolverOptions();
        nint host, memory = 0;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_open_host(
            options.MaxConcurrency,
            options.TranspositionTableMb,
            options.MaximumTranspositionTableMb,
            options.LargeTranspositionTable ? (byte)1 : (byte)0,
            options.Enabled ? (byte)1 : (byte)0,
            &host,
            &memory));
        _handle = new HostHandle(host);
    }


    public IBiddingSystem LoadSystem(string json) {
        ArgumentNullException.ThrowIfNull(json);
        return NativeBiddingSystem.Load(json);
    }


    public IBiddingEngine CreateEngine(IBiddingSystem system) {
        return new NativeBiddingEngine(_handle, system as NativeBiddingSystem ?? throw new ArgumentException("The system was not loaded by this engine.", nameof(system)));
    }


    public AuctionStatus DescribeAuction(Auction auction) {
        var calls = auction.ToNative();
        nint memory = 0;
        CdbStatus status;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_describe_auction(&calls, &status, &memory));

        var levels = new Dictionary<BidColor, int>();
        foreach (var color in TrickTable.Denominations) {
            levels[color] = status.LowestLevel[(int)color - 1];
        }

        return new AuctionStatus(status.Completed != 0, new LegalCalls(levels, status.CanDouble != 0, status.CanRedouble != 0), status.Contract.ToContract());
    }


    public IReadOnlyList<Deal> GenerateDeals(int count, string? seed = null) {
        ArgumentOutOfRangeException.ThrowIfNegative(count);
        var deals = new CdbDeal[count];
        var text = seed.ToUtf8();
        nint memory = 0;

        fixed (CdbDeal* pinned = deals)
        fixed (byte* pinnedSeed = text) {
            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_generate_deals(text.ToText(pinnedSeed), count, pinned, &memory));
        }

        return [.. deals.Select(NativeMapping.ToContract)];
    }


    public HandSummary DescribeHand(Hand hand) {
        nint memory = 0;
        int points, highCardPoints;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_describe_hand(hand.Bits, &points, &highCardPoints, &memory));

        int Length(CardColor color) => hand.Cards.Count(card => card.Color == color);
        return new HandSummary(points, highCardPoints, Length(CardColor.Spades), Length(CardColor.Hearts), Length(CardColor.Diamonds), Length(CardColor.Clubs));
    }


    public PairStrength DescribePair(Deal deal, Contract contract) {
        var (hands, bought) = (deal.ToNative(), contract.ToNative());
        nint memory = 0;
        int points, trumps;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_describe_pair(&hands, &bought, &points, &trumps, &memory));
        return new PairStrength(points, trumps < 0 ? null : trumps);
    }


    public int Score(Contract contract, int tricks, bool vulnerable) {
        var played = contract.ToNative();
        played.Tricks = checked((byte)tricks);
        nint memory = 0;
        int score;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_score(&played, vulnerable ? (byte)1 : (byte)0, &score, &memory));
        return score;
    }


    public int Imps(int difference) {
        nint memory = 0;
        int imps;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_imps(difference, &imps, &memory));
        return imps;
    }


    public SolverStatus DescribeSolver() {
        nint memory = 0;
        int bits, cores;
        CdbText version, platform, details;

        using var answer = new Answer(&memory);
        try {
            answer.Check(NativeMethods.cdb_describe_solver(_handle, &bits, &cores, &version, &platform, &details, &memory));
        }
        catch (EngineException exception) when (exception.Error == EngineError.SolverUnavailable) {
            return new SolverStatus(false, exception.Message);
        }

        return new SolverStatus(true, null, version.Read(), platform.Read(), bits, cores, details.Read());
    }


    public Task<TrickTable> SolveAsync(Deal deal, CancellationToken cancellationToken = default) {
        ArgumentNullException.ThrowIfNull(deal);
        if (cancellationToken.IsCancellationRequested) {
            return Task.FromCanceled<TrickTable>(cancellationToken);
        }

        var pending = new PendingTable(cancellationToken);
        var ticket = Solve(deal, pending);
        var registration = cancellationToken.Register(() => Cancel(ticket));

        // The registration would otherwise live as long as the token.
        pending.Task.ContinueWith(_ => registration.Dispose(), CancellationToken.None, TaskContinuationOptions.ExecuteSynchronously, TaskScheduler.Default);
        return pending.Task;
    }


    public DealAnalysis Analyse(TrickTable table, PlayerPosition dealer, Vulnerability vulnerability, Contract? contract = null) {
        ArgumentNullException.ThrowIfNull(table);

        var tricks = stackalloc byte[20];
        for (var index = 0; index < 20; index++) {
            tricks[index] = (byte)table[(PlayerPosition)(index / 5), TrickTable.Denominations[index % 5]];
        }

        var bought = contract?.ToNative() ?? default;
        var contracts = stackalloc CdbContract[AnalysedContracts];
        CdbAnalysis analysis;
        nint memory = 0;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_analyse(_handle, tricks, (byte)dealer, (byte)vulnerability, &bought, contracts, &analysis, &memory));
        return analysis.ToContract(table, dealer, vulnerability, new ReadOnlySpan<CdbContract>(contracts, AnalysedContracts));
    }


    public void Dispose() => _handle.Dispose();


    private ulong Solve(Deal deal, PendingTable pending) {
        var hands = deal.ToNative();
        var context = GCHandle.Alloc(pending);
        nint memory = 0;
        ulong ticket;

        using var answer = new Answer(&memory);
        try {
            answer.Check(NativeMethods.cdb_solve(_handle, &hands, (void*)GCHandle.ToIntPtr(context), &Solved, &ticket, &memory));
        }
        catch {
            // A deal that was not accepted is never called back about.
            context.Free();
            throw;
        }

        return ticket;
    }


    private void Cancel(ulong ticket) {
        try {
            NativeMethods.cdb_cancel(_handle, ticket);
        }
        catch (ObjectDisposedException) {
            // Closing the host has answered everybody already.
        }
    }


    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void Solved(void* context, int status, byte* tricks, CdbText message) {
        var handle = GCHandle.FromIntPtr((nint)context);
        var pending = (PendingTable)handle.Target!;
        handle.Free();

        switch (status) {
            case NativeMethods.Ok:
                pending.TrySetResult(new TrickTable((seat, color) => tricks[(int)seat * 5 + (int)color - 1]));
                break;
            case NativeMethods.Cancelled:
                pending.TrySetCanceled(pending.Token);
                break;
            default:
                pending.TrySetException(Answer.ToException(status, message.Read()));
                break;
        }
    }


    /// <summary>The caller goes on elsewhere, never on a thread of the solver.</summary>
    private sealed class PendingTable(CancellationToken token) : TaskCompletionSource<TrickTable>(TaskCreationOptions.RunContinuationsAsynchronously) {

        public CancellationToken Token { get; } = token;
    }
}
