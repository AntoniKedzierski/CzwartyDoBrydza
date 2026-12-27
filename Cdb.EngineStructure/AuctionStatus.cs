namespace Cdb.Engine;

/// <summary><paramref name="Contract"/> is the final one once the auction is completed, and null then means that everybody passed.</summary>
public sealed record AuctionStatus(bool Completed, LegalCalls Legal, Contract? Contract);

/// <summary>What the seat on turn may say. A minimum level of 8 means that denomination is gone.</summary>
public sealed record LegalCalls(IReadOnlyDictionary<BidColor, int> MinimumLevel, bool CanDouble, bool CanRedouble) {

    public bool Allows(Call call) => call.Type switch {
        BidType.Pass => true,
        BidType.Double => CanDouble,
        BidType.Redouble => CanRedouble,
        _ => call.Level >= MinimumLevel[call.Color]
    };
}

public sealed record Contract(PlayerPosition Declarer, int Level, BidColor Color, bool IsDoubled, bool IsRedoubled) {

    public override string ToString() => Call.Bid(Level, Color) + (IsDoubled ? " X" : "") + (IsRedoubled ? " XX" : "");
}
