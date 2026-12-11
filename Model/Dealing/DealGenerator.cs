using Model.Enums;

namespace Model.Dealing;

/// <summary>A dealt board: who deals and the four hands.</summary>
public sealed record GeneratedDeal(PlayerPosition Dealer, Dictionary<PlayerPosition, Hand> Hands);

/// <summary>
/// Deals boards without conditions. A batch dealt from a named seed is the same batch the web client and the mobile app deal
/// from that seed: same deck order, same shuffle, same generator.
/// </summary>
public static class DealGenerator {

    public const int HandsInDeal = 4;
    public const int CardsInHand = 13;
    public const int CardsInDeck = 52;

    private static readonly PlayerPosition[] Positions = Enum.GetValues<PlayerPosition>();


    /// <summary>Deals <paramref name="count"/> boards, the dealer rotating N, E, S, W from the first one.</summary>
    public static List<GeneratedDeal> Generate(int count, string? seed = null) {
        var random = DealRandom.FromSeed(seed);
        return [.. Enumerable.Range(0, count).Select(index => Deal(Positions[index % Positions.Length], random))];
    }


    public static GeneratedDeal Deal(PlayerPosition dealer, DealRandom random) {
        var deck = FullDeck();
        random.Shuffle(deck);
        return new GeneratedDeal(dealer, Split(deck, Positions));
    }


    /// <summary>Clubs to spades, two to ace in each - the order the clients build their deck in, which the shuffle depends on.</summary>
    public static List<Card> FullDeck() {
        return [.. from color in Enum.GetValues<CardColor>() from value in Enum.GetValues<CardValue>() select new Card(value, color)];
    }


    /// <summary>Hands out thirteen cards to each seat in turn, in the order the seats are given.</summary>
    public static Dictionary<PlayerPosition, Hand> Split(IReadOnlyList<Card> deck, IReadOnlyList<PlayerPosition> seats) {
        return seats
            .Select((position, index) => (position, hand: new Hand(deck.Skip(index * CardsInHand).Take(CardsInHand))))
            .ToDictionary(entry => entry.position, entry => entry.hand);
    }


    /// <summary>Why the hands are not a whole deal, or null when they are: four different seats, thirteen cards each, no card twice.</summary>
    public static string? Validate(IReadOnlyCollection<(PlayerPosition Position, IReadOnlyCollection<Card> Cards)> hands) {
        if (hands.Count != HandsInDeal || hands.Select(hand => hand.Position).Distinct().Count() != HandsInDeal) {
            return "A deal must consist of four hands held by four different players.";
        }

        if (hands.Any(hand => hand.Cards.Count != CardsInHand)) {
            return "Every hand must hold thirteen cards.";
        }

        if (hands.SelectMany(hand => hand.Cards).Select(card => (card.Value, card.Color)).Distinct().Count() != CardsInDeck) {
            return "A card appears more than once in the deal.";
        }

        return null;
    }
}
