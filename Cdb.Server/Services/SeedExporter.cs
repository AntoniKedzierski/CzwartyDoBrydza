using Microsoft.Extensions.Options;
using Cdb.Server.Configuration;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// The working implementation, registered only when <see cref="SeedOptions.ExportOnChange"/> is on - see
/// <see cref="DisabledSeedExporter"/> for what stands in its place otherwise.
/// </summary>
public sealed class SeedExporter : ISeedExporter {

    private readonly IBiddingSystemStore _store;
    private readonly ILogger<SeedExporter> _logger;
    private readonly SeedOptions _options;


    public SeedExporter(IBiddingSystemStore store, ILogger<SeedExporter> logger, IOptions<SeedOptions> options) {
        _store = store;
        _logger = logger;
        _options = options.Value;
    }


    public bool IsAvailable => true;


    public async Task<SeedExportResult> ExportAllAsync(CancellationToken cancellationToken = default) {
        var directory = SeedFiles.DirectoryFor(_options);
        Directory.CreateDirectory(directory);

        var seeds = await _store.LoadAllSeedsAsync(cancellationToken);
        var written = new List<string>();

        foreach (var seed in seeds) {
            var fileName = SeedFiles.FileNameFor(seed.SystemName);
            await BiddingSystemJson.WriteFileAsync(Path.Combine(directory, fileName), seed, cancellationToken);
            written.Add(fileName);
        }

        // Whatever is left over no longer corresponds to a seed. Leaving it would mean the next start reads back a system the
        // administrator has just renamed or deleted, so the folder is made to mirror the database exactly.
        var expected = new HashSet<string>(written, StringComparer.OrdinalIgnoreCase);
        var removed = new List<string>();

        foreach (var path in Directory.EnumerateFiles(directory, "*.json")) {
            var fileName = Path.GetFileName(path);
            if (!expected.Contains(fileName)) {
                File.Delete(path);
                removed.Add(fileName);
            }
        }

        _logger.LogInformation("Exported {Written} seed file(s) to {Directory}, removed {Removed} stale file(s).", written.Count, directory, removed.Count);
        return new SeedExportResult(directory, written, removed);
    }
}
