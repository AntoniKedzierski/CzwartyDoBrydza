using Model.DoubleDummy.Dds;
using Model.Enums;
using System.Collections.Concurrent;

namespace Model.DoubleDummy;

/// <summary>
/// Drives the native solver. Safe to call from many threads at once: each call rents a native solver of its own from a
/// pool, so the pool grows to as many solvers as calls run side by side, and never shrinks until disposed.
///
/// Nothing here is eager. The library is not loaded until the first deal is asked about, and a machine without it built
/// runs the rest of the application exactly as before - the solver simply reports itself unavailable.
/// </summary>
public sealed class DoubleDummySolver : IDisposable {

    private readonly DoubleDummyOptions _options;

    /// <summary>Solvers not currently in a call.</summary>
    private readonly ConcurrentBag<DdsSolverHandle> _idle = new();

    /// <summary>
    /// Par is a pure function of a finished table and takes microseconds, but it is a call into the library's flat C
    /// interface, which makes no promises about being called from two threads at once. Cheaper to serialise than to check.
    /// </summary>
    private readonly object _parLock = new();

    private readonly object _batchLock = new();

    /// <summary>Null once the library has answered for itself, otherwise why it cannot be used. Evaluated once, on the first question asked.</summary>
    private readonly Lazy<string?> _probe;

    private bool _disposed;


    public DoubleDummySolver(DoubleDummyOptions options) {
        _options = options;
        _probe = new Lazy<string?>(Probe, LazyThreadSafetyMode.ExecutionAndPublication);
    }


    public bool IsAvailable => _probe.Value is null;

    public string? UnavailableReason => _probe.Value;


    /// <summary>What the loaded library says about itself.</summary>
    public DoubleDummyLibrary Library() {
        ThrowIfUnavailable();
        DdsNative.GetDdsInfo(out var info);
        return new DoubleDummyLibrary(info.VersionString, DescribePlatform(info.System), info.NumberOfBits, info.NumberOfCores, info.SystemString);
    }


    /// <summary>Identifies a deal by the very bits that are solved, so a solved table can be kept under it.</summary>
    public static string Key(IReadOnlyDictionary<PlayerPosition, Hand> hands) => DdsMapping.Fingerprint(DdsMapping.ToTableDeal(hands));


    /// <summary>Tricks for every declarer in every denomination. Blocks for as long as the native call runs.</summary>
    public DoubleDummyTable Solve(IReadOnlyDictionary<PlayerPosition, Hand> hands) {
        ObjectDisposedException.ThrowIf(_disposed, this);
        ThrowIfUnavailable();

        var deal = DdsMapping.ToTableDeal(hands);
        var solver = Rent();

        try {
            var code = DdsNative.CalcDdTable(solver, in deal, out var results);
            if (code != DdsNative.NoFault) {
                throw new DdsException(code);
            }

            return DdsMapping.ToTable(results);
        }
        finally {
            _idle.Add(solver);
        }
    }


    /// <summary>
    /// Tables of many deals at once, solved on the library's own worker threads - faster than solving them one by one, because
    /// the library spreads the work and keeps its transposition tables warm between deals. Batches run one at a time.
    /// </summary>
    public DoubleDummyTable[] SolveAll(IReadOnlyList<IReadOnlyDictionary<PlayerPosition, Hand>> deals, int threads) {
        ThrowIfUnavailable();

        var packed = deals.Select(DdsMapping.ToTableDeal).ToArray();
        var results = new DdsTableResults[packed.Length];
        int code;

        lock (_batchLock) {
            code = DdsNative.CalcAllTables(packed.Length, packed, -1, new int[DdsLayout.Denominations], results, IntPtr.Zero, threads);
        }

        if (code != DdsNative.NoFault) {
            throw new DdsException(code);
        }

        return results.Select(DdsMapping.ToTable).ToArray();
    }


    /// <summary>Par for a solved table under the given dealer and vulnerability.</summary>
    public DoubleDummyAnalysis Analyse(DoubleDummyTable table, PlayerPosition dealer, Vulnerability vulnerability) {
        ThrowIfUnavailable();

        var results = DdsMapping.ToResults(table);
        int code;
        DdsParResults par;

        lock (_parLock) {
            code = DdsNative.DealerParBin(in results, out par, (int)dealer, DdsMapping.ToDdsVulnerability(vulnerability));
        }

        if (code != DdsNative.NoFault) {
            throw new DdsException(code);
        }

        return new DoubleDummyAnalysis(dealer, vulnerability, table, par.Score, DdsMapping.ToParContracts(par));
    }


    public void Dispose() {
        if (_disposed) {
            return;
        }

        _disposed = true;

        while (_idle.TryTake(out var solver)) {
            solver.Dispose();
        }
    }


    private void ThrowIfUnavailable() {
        if (_probe.Value is string reason) {
            throw new InvalidOperationException(reason);
        }
    }


    private DdsSolverHandle Rent() {
        if (_idle.TryTake(out var pooled)) {
            return pooled;
        }

        var solver = DdsNative.CreateSolver(
            _options.LargeTranspositionTable ? 1 : 0,
            _options.TranspositionTableMb,
            _options.MaximumTranspositionTableMb);

        if (solver.IsInvalid) {
            solver.Dispose();
            throw new InvalidOperationException("Nie udało się utworzyć solvera DDS - biblioteka odmówiła przydziału pamięci.");
        }

        return solver;
    }


    /// <summary>
    /// Loads the library and makes it prove it is the right one. Everything that can go wrong with a native dependency
    /// goes wrong here rather than in the middle of a call, and says so in terms the caller can pass on.
    ///
    /// The proof is creating a solver rather than asking the library its version: that is the entry point the solver
    /// actually depends on, and the one a 2.x library - which has the same name and most of the same functions - does not
    /// have. The solver it creates goes into the pool, so the first deal does not pay for it twice.
    /// </summary>
    private string? Probe() {
        if (!_options.Enabled) {
            return "Analiza DDS jest wyłączona w konfiguracji.";
        }

        try {
            var solver = DdsNative.CreateSolver(
                _options.LargeTranspositionTable ? 1 : 0,
                _options.TranspositionTableMb,
                _options.MaximumTranspositionTableMb);

            if (solver.IsInvalid) {
                solver.Dispose();
                return "Solver DDS nie zdołał przydzielić pamięci - zmniejsz DoubleDummy:TranspositionTableMb.";
            }

            _idle.Add(solver);
            return null;
        }
        catch (Exception exception) when (exception is DllNotFoundException or EntryPointNotFoundException or BadImageFormatException) {
            return exception switch {
                DllNotFoundException => "Biblioteka DDS nie została znaleziona.",
                EntryPointNotFoundException => "Załadowana biblioteka DDS nie udostępnia wymaganych funkcji - prawdopodobnie jest to inna wersja niż 3.x.",
                _ => "Biblioteka DDS ma niezgodną architekturę - oczekiwana jest wersja 64-bitowa."
            };
        }
    }


    private static string DescribePlatform(int system) {
        return system switch {
            1 => "Windows",
            2 => "Cygwin",
            3 => "Linux",
            4 => "macOS",
            _ => "nieznana platforma"
        };
    }
}


/// <summary>What the loaded native library reports about itself.</summary>
public record DoubleDummyLibrary(string Version, string Platform, int Bits, int Cores, string Details);
