namespace Cdb.Engine;

/// <summary>Who dealt and what has been said so far. Whether the calls are legal is for the engine to say, not for this type.</summary>
public sealed class Auction {

    public PlayerPosition Dealer { get; }

    public IReadOnlyList<Call> Calls { get; }

    public PlayerPosition Turn => SeatOf(Calls.Count);


    public Auction(PlayerPosition dealer, params Call[] calls) : this(dealer, (IEnumerable<Call>)calls) { }


    public Auction(PlayerPosition dealer, IEnumerable<Call> calls) {
        if (!Enum.IsDefined(dealer)) {
            throw new EngineException(EngineError.InvalidAuction, $"There is no seat {(int)dealer}.");
        }

        Dealer = dealer;
        Calls = Array.AsReadOnly(calls.ToArray());
    }


    public PlayerPosition SeatOf(int index) => (PlayerPosition)(((int)Dealer + index) % 4);

    public Auction With(Call call) => new(Dealer, Calls.Append(call));

    public override string ToString() => $"{Dealer}: {string.Join(' ', Calls)}";
}
