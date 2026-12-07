using System.Runtime.CompilerServices;

namespace Cdb.Server.Services;

/// <summary>
/// Locates the <c>Seed</c> folder. The seed files are the source of truth for the curated systems: the server applies them over
/// its database on start, and a developer's server writes them back after every change, ready to commit.
/// </summary>
public static class SeedFiles {

    // With export on, the project's own Seed folder, so exported changes survive a restart; otherwise the copy in the output.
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
