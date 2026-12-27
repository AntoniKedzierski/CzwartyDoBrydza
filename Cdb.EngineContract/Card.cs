namespace Cdb.Engine;

public readonly record struct Card {

    private static readonly string[] Values = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"];
    private static readonly string[] Colors = ["♣", "♢", "♡", "♠"];

    public CardValue Value { get; }

    public CardColor Color { get; }

    /// <summary>Clubs to spades, two to ace in each: 0 is the two of clubs, 51 the ace of spades.</summary>
    public int Index => (int)Color * 13 + (int)Value;


    public Card(CardValue value, CardColor color) {
        if (!Enum.IsDefined(value) || !Enum.IsDefined(color)) {
            throw new EngineException(EngineError.InvalidCard, $"There is no card with value {(int)value} and color {(int)color}.");
        }

        Value = value;
        Color = color;
    }


    public static Card FromIndex(int index) => new((CardValue)(index % 13), (CardColor)(index / 13));

    public override string ToString() => $"{Values[(int)Value]}{Colors[(int)Color]}";
}
