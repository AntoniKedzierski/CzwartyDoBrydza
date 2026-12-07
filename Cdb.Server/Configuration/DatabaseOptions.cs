namespace Cdb.Server.Configuration;

/// <summary>The database engines the server can run on.</summary>
public enum DatabaseProvider {

    /// <summary>A throwaway SQLite database held in memory. It starts empty on every run and is gone when the server stops.</summary>
    Sqlite,

    /// <summary>PostgreSQL, at the address in the <c>Cdb</c> connection string. Schema changes arrive as EF Core migrations.</summary>
    Postgres,
}

/// <summary>
/// Chooses where the data lives. Set in <c>appsettings.Debug.json</c> and <c>appsettings.Release.json</c>, so the build
/// configuration decides it: Debug runs on in-memory SQLite, Release on PostgreSQL.
/// </summary>
public class DatabaseOptions {

    public const string SectionName = "Database";

    /// <summary>
    /// Defaults to PostgreSQL, so a configuration file that forgets to say never ends up on a database that loses its data.
    /// </summary>
    public DatabaseProvider Provider { get; set; } = DatabaseProvider.Postgres;

    /// <summary>
    /// A named shared-cache database rather than a plain <c>:memory:</c> one, so every connection the pool opens sees the same
    /// data. It only stays alive while at least one connection is held open, which the host does for its whole lifetime.
    /// </summary>
    public const string InMemoryConnectionString = "Data Source=CdbDebug;Mode=Memory;Cache=Shared";
}
