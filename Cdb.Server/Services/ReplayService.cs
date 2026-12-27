using Microsoft.AspNetCore.DataProtection;
using System.Text.Json;
using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Sadza człowieka przy gotowym rozdaniu i pozwala mu wylicytować je od nowa przeciwko trzem botom.
/// </summary>
/// <remarks>
/// Serwer nie trzyma nic: każde żądanie odtwarza licytację od początku z nieprzejrzystego stanu, który nosi klient, i
/// zatrzymuje się, gdy znowu przychodzi kolej człowieka. Licytuje ten sam <see cref="TableEngine"/>, co ćwiczenie z
/// botami, ale bez niczego, co ćwiczenie dokłada: nie ma podpowiedzi, sprawdzania odzywek ani ostrzeżeń.
/// </remarks>
public class ReplayService : IReplayService {

    private static readonly JsonSerializerOptions StateJson = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    private readonly IDataProtector _protector;
    private readonly IEngineHost _host;


    public ReplayService(IDataProtectionProvider protection, IEngineHost host) {
        _host = host;

        // Podpisany, a nie tylko zakodowany: przez stan przechodzą trzy ręce, których klient nie ma prawa jeszcze zobaczyć.
        _protector = protection.CreateProtector("Cdb.Replay.v1");
    }


    public ReplayResult Start(IBiddingEngine engine, ReplayStartRequest request) {
        var (deal, _) = DealMapping.Read(request.Dealer, request.Hands);
        if (deal == null) {
            return new ReplayResult(null, "Rozdanie jest niekompletne - potrzeba czterech rąk po trzynaście różnych kart.");
        }

        var data = new ReplayStateData(
            request.SystemId,
            request.Dealer,
            request.Vulnerability,
            request.Player,
            DealMapping.Encode(deal),
            []);

        return new ReplayResult(Describe(engine, data), null);
    }


    public ReplayStateData? Restore(string state) {
        if (string.IsNullOrWhiteSpace(state)) {
            return null;
        }

        try {
            return JsonSerializer.Deserialize<ReplayStateData>(_protector.Unprotect(state), StateJson);
        }
        catch (Exception) {
            // Stan, który już się nie odpakowuje, jest z innego klucza albo podmieniony; tak czy inaczej nie ma czego wznawiać.
            return null;
        }
    }


    public ReplayResult Bid(IBiddingEngine engine, ReplayStateData data, PracticeStoredBid bid) {
        var current = Replay(engine, data);

        if (current.Finished) {
            return new ReplayResult(null, "Licytacja tego rozdania jest już zakończona.");
        }

        if (current.Waiting != data.Player) {
            return new ReplayResult(null, "To nie jest teraz twoja kolej.");
        }

        if (!current.Allows(bid)) {
            return new ReplayResult(null, "Ta odzywka jest nielegalna w tym miejscu licytacji.");
        }

        return new ReplayResult(Describe(engine, data with { Bids = [.. data.Bids, bid] }), null);
    }


    private TableReplay Replay(IBiddingEngine engine, ReplayStateData data) {
        return TableEngine.Replay(_host, engine, DealMapping.Decode(data.Dealer, data.Hands), [data.Player], data.Bids, checkBids: false);
    }


    /// <summary>Stół tak, jak ma go zobaczyć klient, razem ze stanem do oddania z następną odzywką.</summary>
    private ReplayState Describe(IBiddingEngine engine, ReplayStateData data) {
        var replay = Replay(engine, data);

        return new ReplayState(
            _protector.Protect(JsonSerializer.Serialize(data, StateJson)),
            data.Dealer,
            data.Vulnerability,
            data.Player,
            AuctionMapping.MapHand(_host, data.Player, replay.Deal[data.Player]),
            replay.Bidding,
            replay.Waiting == data.Player,
            AuctionMapping.Map(replay.Status.Legal),
            replay.Finished,
            replay.Finished ? TableEngine.Result(_host, replay, 0) : null,
            replay.Error);
    }
}
