namespace Cdb.Server.Configuration;

public class SeedOptions {

    public const string SectionName = "Seed";

    public string AdminUsername { get; set; } = "admin";

    public string AdminPassword { get; set; } = "admin";

    // Overwrite the seed systems with Seed/*.json on startup.
    public bool ApplyOnStartup { get; set; } = true;

    // Write an administrator's changes to seed systems back into the project's Seed folder.
    public bool ExportOnChange { get; set; }

    // Mirror saved deals into the project's LocalDeals folder (only with the in-memory database).
    public bool ArchiveSavedDeals { get; set; }
}
