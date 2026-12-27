namespace Cdb.Engine;

/// <summary>Tricks each seat takes as declarer in each denomination when everyone plays perfectly.</summary>
public sealed class TrickTable {

    public static readonly IReadOnlyList<BidColor> Denominations = [BidColor.Clubs, BidColor.Diamonds, BidColor.Hearts, BidColor.Spades, BidColor.NoTrump];

    private readonly byte[] _tricks;


    internal TrickTable(Func<PlayerPosition, BidColor, int> tricks) {
        _tricks = [.. from seat in Enum.GetValues<PlayerPosition>() from color in Denominations select (byte)tricks(seat, color)];
    }


    public int this[PlayerPosition declarer, BidColor denomination] {
        get {
            if (denomination == BidColor.NoColor) {
                throw new ArgumentOutOfRangeException(nameof(denomination));
            }

            return _tricks[(int)declarer * Denominations.Count + (int)denomination - 1];
        }
    }
}
