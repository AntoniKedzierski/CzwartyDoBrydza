using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Stands in for the exporter when <c>Seed:ExportOnChange</c> is off, as it is in <c>appsettings.Release.json</c>. Reporting <see cref="IsAvailable"/> as false is what keeps the client's
/// "export seeds" command hidden, and a deployed server has no source tree to write into anyway.
/// </summary>
public sealed class DisabledSeedExporter : ISeedExporter {

    public bool IsAvailable => false;

    public Task<SeedExportResult> ExportAllAsync(CancellationToken cancellationToken = default) {
        throw new InvalidOperationException("Seed export is a development-only command and is switched off by Seed:ExportOnChange.");
    }
}
