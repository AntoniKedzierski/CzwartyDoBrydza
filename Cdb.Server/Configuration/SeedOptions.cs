namespace Cdb.Server.Configuration;

/// <summary>
/// What the server seeds and where the seeds go. Set in <c>appsettings.Debug.json</c> and <c>appsettings.Release.json</c>, so
/// the build configuration decides it.
/// </summary>
public class SeedOptions {

    public const string SectionName = "Seed";

    /// <summary>
    /// Bootstrap account for a fresh database. The application needs one account to be usable at all, and the bundled seed
    /// systems need an owner, so exactly one administrator is created.
    /// </summary>
    public string AdminUsername { get; set; } = "admin";

    /// <summary>
    /// Development default. Override with <c>Seed__AdminPassword</c> anywhere the server is reachable by someone else -
    /// the initializer logs a warning outside Development when this is left at its default.
    /// </summary>
    public string AdminPassword { get; set; } = "admin";

    /// <summary>
    /// Applies the seed files over the curated systems on every start: each file overwrites its system and a seed whose file
    /// is gone is removed. Systems owned by an account are never touched.
    /// </summary>
    public bool ApplyOnStartup { get; set; } = true;

    /// <summary>
    /// Writes the seed systems back into the project's <c>Seed</c> folder after every change an administrator makes to one,
    /// and reads them from that folder rather than from the copy beside the assembly, so an edit round trips without a rebuild
    /// and can simply be committed. Only meaningful where the server runs out of a working copy.
    /// </summary>
    public bool ExportOnChange { get; set; }

    /// <summary>
    /// Mirrors saved deals into the project's <c>LocalDeals</c> folder and reads them back on start, so a database that starts
    /// empty on every run does not lose them. Has no effect on PostgreSQL, where the database itself keeps them.
    /// </summary>
    public bool ArchiveSavedDeals { get; set; }
}
