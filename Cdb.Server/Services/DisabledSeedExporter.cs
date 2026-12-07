using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

// Registered when Seed:ExportOnChange is off.
public sealed class DisabledSeedExporter : ISeedExporter {

    public bool IsAvailable => false;

    public Task<SeedExportResult> ExportAllAsync(CancellationToken cancellationToken = default) {
        throw new InvalidOperationException("Seed export is off (Seed:ExportOnChange).");
    }
}
