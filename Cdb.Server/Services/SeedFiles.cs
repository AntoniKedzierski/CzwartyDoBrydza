using System.Runtime.CompilerServices;

namespace Cdb.Server.Services;

/// <summary>
/// Locates the <c>Seed</c> folder. The seed files are the source of truth for the curated systems: the server applies them over
/// its database on start, and a developer's server writes them back after every change, ready to commit.
/// </summary>
public static class SeedFiles {

    /// <summary>
    /// Where seeds are read from and, when <see cref="Configuration.SeedOptions.ExportOnChange"/> is on, written back to.
    /// </summary>
    /// <remarks>
    /// With export on, the server works against the folder git actually tracks, so exporting and restarting round trips without
    /// a rebuild. Otherwise - and wherever the working copy is not there, as on a deployed server - it reads the copy placed
    /// next to the assembly by the <c>Seed</c> content item group.
    /// </remarks>
    public static string DirectoryFor(Configuration.SeedOptions options) {
        var projectDirectory = SourceProjectDirectory();
        if (options.ExportOnChange && projectDirectory != null && System.IO.Directory.Exists(projectDirectory)) {
            return Path.Combine(projectDirectory, "Seed");
        }

        return Path.Combine(AppContext.BaseDirectory, "Seed");
    }


    /// <summary>Strips characters the file system rejects, so a system name can never escape the seed folder.</summary>
    public static string FileNameFor(string systemName) {
        var sanitized = string.Concat(systemName.Select(character => Path.GetInvalidFileNameChars().Contains(character) ? '_' : character)).Trim();
        return $"{(string.IsNullOrEmpty(sanitized) ? "system" : sanitized)}.json";
    }


    /// <summary>
    /// The project directory, derived from the path the compiler embedded for this file. That is what makes the export land in
    /// the working copy rather than in <c>bin</c>, no matter whether the server was started by the SDK or from its build output.
    /// </summary>
    private static string? SourceProjectDirectory([CallerFilePath] string sourcePath = "") {
        return Path.GetDirectoryName(Path.GetDirectoryName(sourcePath));
    }
}
