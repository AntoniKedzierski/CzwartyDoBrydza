using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using Model;
using Model.DoubleDummy;
using Model.Enums;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// The solver as the analysis endpoint uses it: one deal per request, a bounded number of them at a time, and every solved
/// table kept for a while. The solving itself lives in <see cref="DoubleDummySolver"/> in the model.
/// </summary>
/// <remarks>
/// A singleton for two reasons: the native solvers it pools are expensive to create, and the number of them in existence is
/// what bounds how much memory the feature can take.
/// </remarks>
public sealed class DoubleDummyService : IDoubleDummySolver, IDisposable {

    private readonly DoubleDummyOptions _options;
    private readonly ILogger<DoubleDummyService> _logger;
    private readonly DoubleDummySolver _solver;

    /// <summary>Bounds how many deals are in the solver at once, and with that how many native solvers exist at all.</summary>
    private readonly SemaphoreSlim _slots;

    /// <summary>
    /// Solved tables, keyed by the cards themselves. Its own cache rather than the application's, so a size limit can be
    /// put on it without that limit meaning anything to anybody else.
    /// </summary>
    private readonly MemoryCache _tables;

    /// <summary>The solver's own answer about the library, logged once when it is first given.</summary>
    private readonly Lazy<string?> _probe;


    public DoubleDummyService(IOptions<DoubleDummyOptions> options, ILogger<DoubleDummyService> logger) {
        _options = options.Value;
        _logger = logger;
        _solver = new DoubleDummySolver(_options);
        _slots = new SemaphoreSlim(_options.ResolveConcurrency(), _options.ResolveConcurrency());
        _tables = new MemoryCache(new MemoryCacheOptions { SizeLimit = _options.CacheSize });
        _probe = new Lazy<string?>(Probe, LazyThreadSafetyMode.ExecutionAndPublication);
    }


    public bool IsAvailable => _probe.Value is null;

    public string? UnavailableReason => _probe.Value;


    public DoubleDummyInfo Describe() {
        if (_probe.Value is string reason) {
            return new DoubleDummyInfo(false, reason, null, null, null, null);
        }

        var library = _solver.Library();
        return new DoubleDummyInfo(true, null, library.Version, library.Platform, library.Cores, library.Details);
    }


    public async Task<DoubleDummyAnalysis> AnalyseAsync(
        IReadOnlyDictionary<PlayerPosition, Hand> hands,
        PlayerPosition dealer,
        Vulnerability vulnerability,
        CancellationToken cancellationToken) {

        if (_probe.Value is string reason) {
            throw new InvalidOperationException(reason);
        }

        // The table depends on the fifty-two cards and on nothing else, so the same deal at another vulnerability, or the
        // same deal looked at twice, only ever costs the par calculation.
        var key = DoubleDummySolver.Key(hands);
        if (!_tables.TryGetValue(key, out DoubleDummyTable? table) || table == null) {
            await _slots.WaitAsync(cancellationToken);

            try {
                // The last point at which giving up is still free: past here the request is a single call into C++ that runs
                // to completion whatever happens to the caller.
                cancellationToken.ThrowIfCancellationRequested();
                table = await Task.Run(() => _solver.Solve(hands), cancellationToken);
            }
            finally {
                _slots.Release();
            }

            _tables.Set(key, table, new MemoryCacheEntryOptions {
                Size = 1,
                SlidingExpiration = TimeSpan.FromMinutes(_options.CacheMinutes)
            });
        }

        return _solver.Analyse(table, dealer, vulnerability);
    }


    public void Dispose() {
        _solver.Dispose();
        _tables.Dispose();
        _slots.Dispose();
    }


    private string? Probe() {
        var reason = _solver.UnavailableReason;
        if (reason is not null) {
            _logger.LogWarning("Analiza rozdań będzie niedostępna: {Reason}", reason);
            return reason;
        }

        var library = _solver.Library();
        _logger.LogInformation(
            "DDS {Version} załadowany ({Platform}, {Bits}-bit, {Cores} rdzeni). Równoległość: {Concurrency}, tablica transpozycji: {DefaultMb}-{MaximumMb} MB.",
            library.Version,
            library.Platform,
            library.Bits,
            library.Cores,
            _options.ResolveConcurrency(),
            _options.TranspositionTableMb,
            _options.MaximumTranspositionTableMb);

        return null;
    }
}
