using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace Cdb.Server.Data;

/// <summary>
/// Used by <c>dotnet ef</c> only. Building the real host would demand a configured connection string and would run the startup
/// initializer, so migrations are scaffolded against a context that merely knows it targets PostgreSQL.
/// </summary>
public class DatabaseContextFactory : IDesignTimeDbContextFactory<DatabaseContext> {

    public DatabaseContext CreateDbContext(string[] args) {
        var connectionString = Environment.GetEnvironmentVariable("ConnectionStrings__Default") ?? "Host=localhost;Port=5432;Database=cdb;Username=postgres;Password=postgres";
        var options = new DbContextOptionsBuilder<DatabaseContext>().UseNpgsql(connectionString).Options;

        return new DatabaseContext(options);
    }
}
