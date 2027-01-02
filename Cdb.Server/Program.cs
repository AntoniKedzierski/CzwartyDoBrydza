using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Http.Extensions;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration.Json;
using Microsoft.Extensions.Options;
using System.Text.Json;
using System.Text.Json.Serialization;
using Cdb.Engine;
using Cdb.Engine.Native;
using Cdb.Server.Configuration;
using Cdb.Server.Data;
using Cdb.Server.Filters;
using Cdb.Server.Hubs;
using Cdb.Server.Services;

namespace Cdb.Server;

public partial class Program {

    /// <summary>Where the application lives on the site: the client, the API and the hub. The same as <c>base</c> in vite.config.js.</summary>
    private const string AppRoot = "/app";


    private static async Task Main(string[] args) {

        var builder = WebApplication.CreateBuilder(args);

        builder.Services.AddControllers(options => {
            // Every method that is not a read has to carry an antiforgery token. See the filter for why MVC's own is not used.
            options.Filters.Add<AntiforgeryFilter>();
        }).AddJsonOptions(options => {
            // Enums travel as names so the generated TypeScript models stay readable and stable.
            options.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter());
            options.JsonSerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull;
        });

        AddBuildConfigurationSettings(builder);

        // Secrets arrive as files in /run/secrets (ConnectionStrings__Default and the like), so they have to be in place before
        // anything below reads the configuration.
        builder.Configuration.AddKeyPerFile("/run/secrets", optional: true);

        var database = builder.Configuration.GetSection(DatabaseOptions.SectionName).Get<DatabaseOptions>() ?? new DatabaseOptions();
        var seed = builder.Configuration.GetSection(SeedOptions.SectionName).Get<SeedOptions>() ?? new SeedOptions();

        if (database.Provider == DatabaseProvider.Sqlite) {
            // The in-memory database lives only while a connection to it is open.
            var keepAlive = new SqliteConnection(DatabaseOptions.InMemoryConnectionString);
            keepAlive.Open();
            builder.Services.AddSingleton(keepAlive);
            builder.Services.AddDbContext<DatabaseContext>(options => options.UseSqlite(DatabaseOptions.InMemoryConnectionString));
        }
        else {
            var defaultConnection = builder.Configuration.GetConnectionString("Default");
            // Resolved lazily: build-time OpenAPI generation builds the host without a database.
            // No EnableRetryOnFailure: BiddingSystemStore opens its own transactions, which a retrying strategy refuses.
            builder.Services.AddDbContext<DatabaseContext>(options => options
                .UseNpgsql(defaultConnection ?? throw new InvalidOperationException("Connection string 'Default' is not configured."))
            );
        }

        builder.Services.Configure<SeedOptions>(builder.Configuration.GetSection(SeedOptions.SectionName));
        builder.Services.Configure<AnalysisOptions>(builder.Configuration.GetSection(AnalysisOptions.SectionName));
        builder.Services.Configure<SolverOptions>(builder.Configuration.GetSection(AnalysisOptions.SectionName));

        // One for the process: it owns the pool of native solvers, which it does not load until a deal is actually sent to it.
        builder.Services.AddSingleton<IEngineHost>(services => new NativeEngineHost(services.GetRequiredService<IOptions<SolverOptions>>().Value));
        builder.Services.AddSingleton<ISystemEditor, NativeSystemEditor>();
        builder.Services.AddSingleton<EngineCache>();
        builder.Services.AddScoped<IEngineProvider, EngineProvider>();

        builder.Services.AddSingleton<IPasswordHasher, Pbkdf2PasswordHasher>();
        builder.Services.AddScoped<IUserService, UserService>();
        builder.Services.AddScoped<IBiddingSystemStore, BiddingSystemStore>();
        builder.Services.AddScoped<LegacyDatabaseUpgrader>();

        if (seed.ExportOnChange) {
            builder.Services.AddScoped<ISeedExporter, SeedExporter>();
        }
        else {
            builder.Services.AddScoped<ISeedExporter, DisabledSeedExporter>();
        }

        if (seed.ArchiveSavedDeals) {
            builder.Services.AddScoped<ISavedDealArchive, SavedDealArchive>();
        }
        else {
            builder.Services.AddScoped<ISavedDealArchive, DisabledSavedDealArchive>();
        }

        builder.Services.AddScoped<ISavedDealStore, SavedDealStore>();
        builder.Services.AddSingleton<IBiddingSimulator, BiddingSimulator>();
        builder.Services.AddSingleton<IPracticeService, PracticeService>();
        builder.Services.AddSingleton<IReplayService, ReplayService>();

        // Holds the cache of tables it has already worked out, so it has to outlive a request.
        builder.Services.AddSingleton<IDoubleDummySolver, DoubleDummyService>();

        builder.Services.AddScoped<IFriendService, FriendService>();

        // The live half of the application: who is connected, who has been invited, and the tables in progress. All three are
        // singletons holding nothing but memory, which is why the application has to run as a single instance.
        builder.Services.AddSingleton<IPresenceTracker, PresenceTracker>();
        builder.Services.AddSingleton<IDuoSessionService, DuoSessionService>();
        builder.Services.AddSingleton<ITableNotifier, TableNotifier>();
        builder.Services.AddSingleton<ITrioService, TrioService>();
        builder.Services.AddSingleton<ITrioNotifier, TrioNotifier>();

        builder.Services.AddSignalR().AddJsonProtocol(options => {
            // Matched to the controllers, so a contract reads the same whether it arrived over the hub or over a request.
            options.PayloadSerializerOptions.Converters.Add(new JsonStringEnumConverter());
            options.PayloadSerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.CamelCase;
            options.PayloadSerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull;
        });

        builder.Services.AddHostedService<DatabaseInitializer>();

        // A plain authentication cookie: the client is served from the same origin, so there is no token to hand around.
        // SameSite=Lax keeps it off most cross-site requests; the antiforgery pair registered below covers what Lax does not,
        // which is a top level form post.
        builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(options => {
            options.Cookie.Name = "cdb.auth";
            options.Cookie.HttpOnly = true;
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = CookieSecurePolicy.SameAsRequest;
            options.ExpireTimeSpan = TimeSpan.FromDays(90);
            options.SlidingExpiration = true;

            // The API has no login page to redirect to; the SPA routes to one itself once it sees the status code.
            options.Events.OnRedirectToLogin = context => {
                context.Response.StatusCode = StatusCodes.Status401Unauthorized;
                return Task.CompletedTask;
            };
            options.Events.OnRedirectToAccessDenied = context => {
                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                return Task.CompletedTask;
            };
        });

        builder.Services.AddAuthorization();

        // The authentication cookie rides along on any request the browser makes to this origin, including one a foreign page
        // provoked, and SameSite=Lax does not stop a top level form post. The token pair is what makes a mutating call prove it
        // came from this application: the client asks for it at /app/api/auth/csrf and returns it in a header, having no hidden
        // form field to carry it in.
        builder.Services.AddAntiforgery(options => {
            options.HeaderName = "X-CSRF-TOKEN";
            options.Cookie.Name = "cdb.csrf";
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = CookieSecurePolicy.SameAsRequest;
        });

        // Cookie signing keys live in the database, so a new container does not sign everybody out.
        if (database.Provider == DatabaseProvider.Postgres) {
            builder.Services.AddDataProtection()
                .PersistKeysToDbContext<DatabaseContext>()
                .SetApplicationName("Cdb");
        }

        builder.Services.AddOpenApi();

        // Caddy terminates TLS and forwards plain HTTP; without X-Forwarded-Proto UseHttpsRedirection would loop.
        builder.Services.Configure<ForwardedHeadersOptions>(options => {
            options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto | ForwardedHeaders.XForwardedHost;

            // Caddy's container address is not fixed. The app is reachable only through the Docker network.
            options.KnownIPNetworks.Clear();
            options.KnownProxies.Clear();
        });

        var app = builder.Build();

        app.UseForwardedHeaders();

        // Answered ahead of everything else, and deliberately ahead of UseHttpsRedirection: the container probe reaches the
        // server over plain HTTP from inside the container, where there is no TLS to be redirected to and no proxy to set
        // X-Forwarded-Proto. It reports that the host is up and serving and nothing more - a database that is down must not
        // get a healthy application restarted underneath it.
        app.Map("/healthz", branch => branch.Run(context => {
            context.Response.StatusCode = StatusCodes.Status200OK;
            context.Response.ContentType = "text/plain";
            return context.Response.WriteAsync("OK");
        }));

        // The SPA is copied into wwwroot at publish time, so it is not part of the build-time
        // static asset manifest that MapStaticAssets relies on. Vite already fingerprints the
        // emitted file names, so plain static file serving is sufficient.
        app.UseStaticFiles(new StaticFileOptions { RequestPath = AppRoot });

        // In development the mobile client comes in over plain HTTP: a phone does not trust the certificate of localhost.
        if (!app.Environment.IsDevelopment()) {
            app.UseHttpsRedirection();
        }

        app.UseAuthentication();
        app.UseAuthorization();

        var application = app.MapGroup(AppRoot);
        application.MapControllers();
        application.MapHub<TableHub>("/hubs/table");
        application.MapFallbackToFile("/index.html");

        if (app.Environment.IsDevelopment()) {
            application.MapOpenApi();
        }

        // The two pages outside the application. The client draws both, and decides where "/" leads.
        app.MapFallbackToFile("/", "/index.html");
        app.MapFallbackToFile("/login", "/index.html");

        // Links from before the application moved under /app - shared deals above all.
        foreach (var moved in new[] { "/tools/{**path}", "/account/{**path}" }) {
            app.MapGet(moved, (HttpRequest request) => Results.LocalRedirect(AppRoot + request.GetEncodedPathAndQuery())).ExcludeFromDescription();
        }

        await app.RunAsync();
    }


    // appsettings.{Debug|Release}.json, placed right after the other appsettings files so the environment still overrides it.
    private static void AddBuildConfigurationSettings(WebApplicationBuilder builder) {
        var sources = builder.Configuration.Sources;
        var index = sources.ToList().FindLastIndex(source => source is JsonConfigurationSource { Path: { } path } && path.StartsWith("appsettings"));
        sources.Insert(index + 1, new JsonConfigurationSource { Path = $"appsettings.{BuildInfo.Configuration}.json", Optional = true, ReloadOnChange = true });
    }
}
