using Cdb.Engine;
using Cdb.Engine.Documents;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Caching.Memory;

namespace Cdb.Server.Services;

/// <summary>Engines of the systems in use. A system takes tens of milliseconds to load, and a table asks for it with every bid.</summary>
public sealed class EngineCache : IDisposable {

    private static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(5);

    private readonly MemoryCache _engines = new(new MemoryCacheOptions { SizeLimit = 200 });


    public IBiddingEngine? Find(Guid systemId, DateTimeOffset version) => _engines.Get<IBiddingEngine>((systemId, version));


    /// <summary>The version is part of the key, so a saved system is loaded afresh and its old engine simply expires.</summary>
    public void Keep(Guid systemId, DateTimeOffset version, IBiddingEngine engine) {
        _engines.Set((systemId, version), engine, new MemoryCacheEntryOptions { Size = 1, SlidingExpiration = Lifetime });
    }


    public void Dispose() => _engines.Dispose();
}


public interface IEngineProvider {

    /// <summary>The engine of a system the caller may use, under the rules of <see cref="IBiddingSystemStore.GetAsync"/>.</summary>
    Task<SystemOperation<IBiddingEngine>> GetAsync(Guid systemId, Guid userId, bool isAdmin, CancellationToken cancellationToken = default);
}


public class EngineProvider : IEngineProvider {

    private readonly IBiddingSystemStore _store;
    private readonly IEngineHost _host;
    private readonly EngineCache _cache;


    public EngineProvider(IBiddingSystemStore store, IEngineHost host, EngineCache cache) {
        _store = store;
        _host = host;
        _cache = cache;
    }


    public async Task<SystemOperation<IBiddingEngine>> GetAsync(Guid systemId, Guid userId, bool isAdmin, CancellationToken cancellationToken = default) {
        var version = await _store.VersionAsync(systemId, userId, isAdmin, cancellationToken);
        if (version.Result != SystemAccessResult.Success) {
            return SystemOperation<IBiddingEngine>.Fail(version.Result);
        }

        var engine = _cache.Find(systemId, version.Value);
        if (engine != null) {
            return SystemOperation<IBiddingEngine>.Ok(engine);
        }

        var system = await _store.GetAsync(systemId, userId, isAdmin, cancellationToken);
        if (system.Result != SystemAccessResult.Success) {
            return SystemOperation<IBiddingEngine>.Fail(system.Result);
        }

        try {
            engine = _host.CreateEngine(_host.LoadSystem(BiddingSystemJson.DumpSystem(system.Value!)));
        }
        catch (EngineException exception) when (exception.Error == EngineError.InvalidSystem) {
            return SystemOperation<IBiddingEngine>.Fail(SystemAccessResult.Unplayable);
        }

        _cache.Keep(systemId, version.Value, engine);
        return SystemOperation<IBiddingEngine>.Ok(engine);
    }


    /// <summary>What to tell the player who asked for an engine and did not get one.</summary>
    internal static string Explain(SystemAccessResult result) {
        return result == SystemAccessResult.Unplayable
            ? "Tym systemem nie da się licytować - brakuje w nim otwarć albo obrony."
            : "Nie znaleziono systemu licytacyjnego.";
    }
}


internal static class EngineRefusal {

    /// <summary>The answer to a request whose system could not be bid with.</summary>
    public static ActionResult Refusal(this SystemOperation<IBiddingEngine> operation) {
        var message = EngineProvider.Explain(operation.Result);
        return operation.Result == SystemAccessResult.Unplayable ? new BadRequestObjectResult(message) : new NotFoundObjectResult(message);
    }
}
