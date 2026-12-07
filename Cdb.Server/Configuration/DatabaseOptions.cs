namespace Cdb.Server.Configuration;

public enum DatabaseProvider { Sqlite, Postgres }

public class DatabaseOptions {

    public const string SectionName = "Database";

    public DatabaseProvider Provider { get; set; } = DatabaseProvider.Postgres;

    // Shared cache, so every pooled connection sees the same in-memory database.
    public const string InMemoryConnectionString = "Data Source=CdbDebug;Mode=Memory;Cache=Shared";
}
