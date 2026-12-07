using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Writes the seed systems out of the database and into the working copy, so a developer can commit them and share them with
/// the team. This is the other half of the loop that <see cref="SeedFiles"/> describes: startup reads the files, this writes them.
/// </summary>
public interface ISeedExporter {

    /// <summary>False unless <c>Seed:ExportOnChange</c> is on in the build configuration's appsettings.</summary>
    bool IsAvailable { get; }

    /// <summary>Replaces the contents of the seed folder with the seeds currently in the database.</summary>
    Task<SeedExportResult> ExportAllAsync(CancellationToken cancellationToken = default);
}
