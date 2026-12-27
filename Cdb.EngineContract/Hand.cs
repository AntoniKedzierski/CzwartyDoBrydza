using System.Numerics;

namespace Cdb.Engine;

/// <summary>Thirteen different cards, one bit each at <see cref="Card.Index"/>.</summary>
public readonly record struct Hand {

    public const int Size = 13;

    private const ulong FullDeck = (1UL << 52) - 1;

    public ulong Bits { get; }


    public Hand(ulong bits) {
        if ((bits & ~FullDeck) != 0 || BitOperations.PopCount(bits) != Size) {
            throw new EngineException(EngineError.InvalidHand, "A hand must hold thirteen different cards.");
        }

        Bits = bits;
    }


    public Hand(IEnumerable<Card> cards) : this(Pack(cards)) { }


    /// <summary>Spades first, the ace first in each suit.</summary>
    public IReadOnlyList<Card> Cards {
        get {
            var bits = Bits;
            return [.. Enumerable.Range(0, 52).Reverse().Where(index => (bits >> index & 1) == 1).Select(Card.FromIndex)];
        }
    }


    public override string ToString() => string.Join(' ', Cards);


    private static ulong Pack(IEnumerable<Card> cards) {
        var bits = 0UL;

        foreach (var card in cards) {
            var bit = 1UL << card.Index;
            if ((bits & bit) != 0) {
                throw new EngineException(EngineError.InvalidHand, $"The hand holds {card} twice.");
            }

            bits |= bit;
        }

        return bits;
    }
}
