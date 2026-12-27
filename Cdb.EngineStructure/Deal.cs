namespace Cdb.Engine;

/// <summary>Who deals and the four hands, which together make a whole deck.</summary>
public sealed record Deal {

    public PlayerPosition Dealer { get; }

    public Hand North { get; }

    public Hand East { get; }

    public Hand South { get; }

    public Hand West { get; }


    public Deal(PlayerPosition dealer, Hand north, Hand east, Hand south, Hand west) {
        if (!Enum.IsDefined(dealer)) {
            throw new EngineException(EngineError.InvalidDeal, $"There is no seat {(int)dealer}.");
        }

        // Each hand holds thirteen cards, so four of them cover the deck only when no card repeats.
        if ((north.Bits | east.Bits | south.Bits | west.Bits) != (1UL << 52) - 1) {
            throw new EngineException(EngineError.InvalidDeal, "The four hands do not make a whole deck.");
        }

        (Dealer, North, East, South, West) = (dealer, north, east, south, west);
    }


    public Hand this[PlayerPosition seat] => seat switch {
        PlayerPosition.North => North,
        PlayerPosition.East => East,
        PlayerPosition.South => South,
        PlayerPosition.West => West,
        _ => throw new ArgumentOutOfRangeException(nameof(seat))
    };
}
