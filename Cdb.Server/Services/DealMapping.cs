using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>Reads a deal that arrived from a client, or out of a stored state.</summary>
internal static class DealMapping {

    /// <summary>The deal, or why the hands do not make one.</summary>
    public static (Deal? Deal, string? Problem) Read(PlayerPosition dealer, IReadOnlyList<SimulationHandRequest> hands) {
        if (hands.Count != 4 || hands.Select(hand => hand.Position).Distinct().Count() != 4) {
            return (null, "A deal must consist of four hands held by four different players.");
        }

        if (hands.Any(hand => hand.Cards.Count != Hand.Size)) {
            return (null, "Every hand must hold thirteen cards.");
        }

        try {
            var bySeat = hands.ToDictionary(hand => hand.Position, hand => new Hand(hand.Cards.Select(card => new Card(card.Value, card.Color))));
            return (Build(dealer, seat => bySeat[seat]), null);
        }
        catch (EngineException exception) when (exception.Error is EngineError.InvalidHand or EngineError.InvalidDeal) {
            return (null, "A card appears more than once in the deal.");
        }
    }


    /// <summary>The four hands from north round to west, short enough to travel in the state a client carries.</summary>
    public static IReadOnlyList<string> Encode(Deal deal) {
        return [.. Enum.GetValues<PlayerPosition>().Select(seat => CardCodec.Encode(deal[seat].Cards))];
    }


    public static Deal Decode(PlayerPosition dealer, IReadOnlyList<string> hands) {
        return Build(dealer, seat => new Hand(CardCodec.Decode(hands[(int)seat]) ?? throw new InvalidOperationException("The deal state is corrupted.")));
    }


    private static Deal Build(PlayerPosition dealer, Func<PlayerPosition, Hand> hand) {
        return new Deal(dealer, hand(PlayerPosition.North), hand(PlayerPosition.East), hand(PlayerPosition.South), hand(PlayerPosition.West));
    }
}
