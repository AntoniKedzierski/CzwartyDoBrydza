namespace Cdb.Engine;

/// <summary>One call of the auction. A pass, a double and a redouble have neither a level nor a color.</summary>
public readonly record struct Call {

    private static readonly string[] Colors = ["", "♣", "♢", "♡", "♠", "NT"];

    public static readonly Call Pass = new(BidType.Pass);
    public static readonly Call Double = new(BidType.Double);
    public static readonly Call Redouble = new(BidType.Redouble);

    public BidType Type { get; }

    public BidColor Color { get; }

    public int? Level { get; }


    public Call(BidType type, BidColor color = BidColor.NoColor, int? level = null) {
        var valid = type == BidType.Submit
            ? level is >= 1 and <= 7 && color != BidColor.NoColor && Enum.IsDefined(color)
            : level == null && color == BidColor.NoColor && Enum.IsDefined(type);

        if (!valid) {
            throw new EngineException(EngineError.InvalidCall, $"There is no call of type {type} with level {level?.ToString() ?? "none"} and color {color}.");
        }

        (Type, Color, Level) = (type, color, level);
    }


    public static Call Bid(int level, BidColor color) => new(BidType.Submit, color, level);


    public override string ToString() => Type switch {
        BidType.Pass => "Pass",
        BidType.Double => "X",
        BidType.Redouble => "XX",
        _ => $"{Level}{Colors[(int)Color]}"
    };
}
