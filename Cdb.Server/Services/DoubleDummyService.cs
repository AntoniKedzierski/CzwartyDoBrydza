using Cdb.Engine;
using Cdb.Server.Configuration;
using Cdb.Server.Contracts;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;

namespace Cdb.Server.Services;

/// <summary>
/// The solver as the analysis endpoint uses it: one deal per request, and every solved table kept for a while. The solvers and the
/// queue to them belong to <see cref="IEngineHost"/>.
/// </summary>
public sealed class DoubleDummyService : IDoubleDummySolver, IDisposable {

    private readonly IEngineHost _host;
    private readonly AnalysisOptions _options;
    private readonly ILogger<DoubleDummyService> _logger;

    /// <summary>
    /// Solved tables, keyed by the cards themselves. Its own cache rather than the application's, so a size limit can be
    /// put on it without that limit meaning anything to anybody else.
    /// </summary>
    private readonly MemoryCache _tables;

    /// <summary>The solver's own answer about the library, logged once when it is first given.</summary>
    private readonly Lazy<SolverStatus> _status;


    public DoubleDummyService(IEngineHost host, IOptions<AnalysisOptions> options, ILogger<DoubleDummyService> logger) {
        _host = host;
        _options = options.Value;
        _logger = logger;
        _tables = new MemoryCache(new MemoryCacheOptions { SizeLimit = _options.CacheSize });
        _status = new Lazy<SolverStatus>(Probe, LazyThreadSafetyMode.ExecutionAndPublication);
    }


    public bool IsAvailable => _status.Value.Available;

    public string? UnavailableReason => _status.Value.UnavailableReason;


    public DoubleDummyInfo Describe() {
        var status = _status.Value;
        return new DoubleDummyInfo(status.Available, status.UnavailableReason, status.Version, status.Platform, status.Cores, status.Details);
    }


    public async Task<DealAnalysis> AnalyseAsync(Deal deal, Vulnerability vulnerability, Contract? contract, CancellationToken cancellationToken) {
        // The table depends on the fifty-two cards and on nothing else, so the same deal at another vulnerability, or the
        // same deal looked at twice, only ever costs the par calculation.
        var key = (deal.North, deal.East, deal.South, deal.West);

        if (!_tables.TryGetValue(key, out TrickTable? table) || table == null) {
            table = await _host.SolveAsync(deal, cancellationToken);

            _tables.Set(key, table, new MemoryCacheEntryOptions {
                Size = 1,
                SlidingExpiration = TimeSpan.FromMinutes(_options.CacheMinutes)
            });
        }

        return _host.Analyse(table, deal.Dealer, vulnerability, contract);
    }


    public void Dispose() => _tables.Dispose();


    private SolverStatus Probe() {
        var status = _host.DescribeSolver();

        if (status.Available) {
            _logger.LogInformation("DDS {Version} załadowany ({Platform}, {Bits}-bit, {Cores} rdzeni).", status.Version, status.Platform, status.Bits, status.Cores);
        }
        else {
            _logger.LogWarning("Analiza rozdań będzie niedostępna: {Reason}", status.UnavailableReason);
        }

        return status;
    }
}
