using Microsoft.AspNetCore.DataProtection;
using System.Text.Json;
using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Sits the human down at a table with three bots. Nothing is kept on the server: every request rebuilds the deal from the
/// opaque state the client carries, replays the auction through <see cref="TableEngine"/> and stops as soon as it is the
/// human turn again.
/// </summary>
public class PracticeService : IPracticeService {

    /// <summary>The human always sits South, so the table is drawn the same way every time.</summary>
    private const PlayerPosition HumanSeat = PlayerPosition.South;

    private static readonly JsonSerializerOptions StateJson = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    private readonly IDataProtector _protector;
    private readonly IEngineHost _host;


    public PracticeService(IDataProtectionProvider protection, IEngineHost host) {
        _host = host;

        // Signed rather than merely encoded: the hands the client must not see yet travel through it, and so does the deal it
        // will be graded on. A client cannot read them out and cannot hand back a deal it made up.
        _protector = protection.CreateProtector("Cdb.Practice.v1");
    }


    public PracticeResult Start(IBiddingEngine engine, PracticeStartRequest request) {
        if (request.OpeningNodeId is Guid opening && engine.System.FindOpening(opening) == null) {
            return new PracticeResult(null, "Nie znaleziono ćwiczonego otwarcia w tym systemie.");
        }

        if (request.DefenceNodeId is Guid defence && engine.System.FindDefence(defence) == null) {
            return new PracticeResult(null, "Nie znaleziono ćwiczonej obrony w tym systemie.");
        }

        // A defence is made after the opponents opened, an opening by the practising side: no auction has both.
        if (request.OpeningNodeId != null && request.DefenceNodeId != null) {
            return new PracticeResult(null, "Otwarcia i obrony nie da się ćwiczyć w jednym rozdaniu - wybierz jedno z nich.");
        }

        if (!string.IsNullOrWhiteSpace(request.Convention) && !engine.System.HasConvention(request.Convention)) {
            return new PracticeResult(null, "Nie znaleziono ćwiczonej konwencji w tym systemie.");
        }

        var dealt = engine.DealForPractice(new PracticeRequest {
            Seed = request.Seed,
            Index = request.DealIndex,
            Seats = [HumanSeat],
            Role = request.Role,
            OpeningId = request.OpeningNodeId,
            DefenceId = request.DefenceNodeId,
            Convention = request.Convention
        });

        if (dealt == null) {
            return new PracticeResult(null, NotFound(request));
        }

        var data = new PracticeStateData(request.SystemId, request.DealIndex, dealt.Deal.Dealer, HumanSeat, request.OpeningNodeId, request.CheckBids, DealMapping.Encode(dealt.Deal), []);
        return new PracticeResult(Describe(engine, data), null);
    }


    /// <summary>Why no deal came out of the search, in the terms of what the player asked to practise.</summary>
    private static string NotFound(PracticeStartRequest request) {
        if (string.IsNullOrWhiteSpace(request.Convention) && request.DefenceNodeId == null) {
            return "Nie da się rozdać ręki spełniającej warunki tego otwarcia - sprawdź zakresy punktów i kart.";
        }

        if (string.IsNullOrWhiteSpace(request.Convention)) {
            return "Nie udało się znaleźć rozdania, w którym boty bronią się w ten sposób. Najwyraźniej trafia się bardzo rzadko - spróbuj ponownie albo wybierz inną obronę.";
        }

        if (request.OpeningNodeId != null) {
            return "Nie udało się znaleźć rozdania, w którym po tym otwarciu boty używają tej konwencji. Spróbuj ponownie albo zmień otwarcie.";
        }

        if (request.DefenceNodeId != null) {
            return "Nie udało się znaleźć rozdania, w którym po tej obronie boty używają tej konwencji. Spróbuj ponownie albo zmień obronę.";
        }

        return "Nie udało się znaleźć rozdania, w którym boty używają tej konwencji. Najwyraźniej trafia się bardzo rzadko - spróbuj ponownie albo wybierz inną.";
    }


    public PracticeStateData? Restore(string state) {
        if (string.IsNullOrWhiteSpace(state)) {
            return null;
        }

        try {
            return JsonSerializer.Deserialize<PracticeStateData>(_protector.Unprotect(state), StateJson);
        }
        catch (Exception) {
            // A state that no longer unprotects is one from an older key or a tampered one; either way there is no deal to resume.
            return null;
        }
    }


    public PracticeResult Bid(IBiddingEngine engine, PracticeStateData data, PracticeStoredBid bid) {
        var current = Replay(engine, data);

        if (current.Finished) {
            return new PracticeResult(null, "Licytacja tego rozdania jest już zakończona.");
        }

        if (current.Waiting != data.Player) {
            return new PracticeResult(null, "To nie jest teraz twoja kolej.");
        }

        if (!current.Allows(bid)) {
            return new PracticeResult(null, "Ta odzywka jest nielegalna w tym miejscu licytacji.");
        }

        return new PracticeResult(Describe(engine, data with { Bids = [.. data.Bids, bid] }), null);
    }


    public PracticeHint? Hint(IBiddingEngine engine, PracticeStateData data) {
        var current = Replay(engine, data);
        return current.Waiting == data.Player ? AuctionMapping.MapHint(current.Advice) : null;
    }


    private TableReplay Replay(IBiddingEngine engine, PracticeStateData data) {
        return TableEngine.Replay(_host, engine, DealMapping.Decode(data.Dealer, data.Hands), [data.Player], data.Bids, data.CheckBids);
    }


    /// <summary>The table as the client should see it, with the state to hand straight back with the next bid.</summary>
    private PracticeState Describe(IBiddingEngine engine, PracticeStateData data) {
        var replay = Replay(engine, data);

        return new PracticeState(
            _protector.Protect(JsonSerializer.Serialize(data, StateJson)),
            data.DealIndex,
            data.Dealer,
            Board.VulnerabilityOf(data.DealIndex),
            data.Player,
            AuctionMapping.MapHand(_host, data.Player, replay.Deal[data.Player]),
            replay.Bidding,
            replay.WarningsFor(data.Player),
            replay.Waiting == data.Player,
            AuctionMapping.Map(replay.Status.Legal),
            replay.Finished,
            replay.Finished ? TableEngine.Result(_host, replay, data.DealIndex) : null,
            replay.Error);
    }
}
