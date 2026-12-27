namespace Cdb.Engine;

/// <summary>What to deal for. With nothing chosen the deal is simply random.</summary>
public sealed record PracticeRequest {

    /// <summary>With a seed every deal of a session can be dealt again from its index.</summary>
    public string? Seed { get; init; }

    /// <summary>Which deal of the session it is. The dealer goes round the table with it, unless the deal had to be searched for.</summary>
    public int Index { get; init; }

    /// <summary>The seats that practise. When there are more, the one a deal is about is drawn.</summary>
    public IReadOnlyList<PlayerPosition> Seats { get; init; } = [PlayerPosition.South];

    public PracticeRole Role { get; init; }

    /// <summary>An opening the practising side makes. Excludes <see cref="DefenceId"/>.</summary>
    public Guid? OpeningId { get; init; }

    public Guid? DefenceId { get; init; }

    /// <summary>A convention that has to come up, after the chosen opening or defence if there is one.</summary>
    public string? Convention { get; init; }
}

/// <summary><paramref name="Seat"/> is the practising seat the deal is about.</summary>
public sealed record PracticeDeal(Deal Deal, PlayerPosition Seat);

/// <summary>Conditions of the boards of a session, counted from zero.</summary>
public static class Board {

    private static readonly Vulnerability[] Rotation = [Vulnerability.None, Vulnerability.NorthSouth, Vulnerability.EastWest, Vulnerability.Both];


    public static PlayerPosition DealerOf(int index) => (PlayerPosition)(index & 3);

    public static Vulnerability VulnerabilityOf(int index) => Rotation[index & 3];

    /// <summary>The cycle of sixteen boards used in tournaments, where the vulnerability does not follow the dealer.</summary>
    public static Vulnerability TournamentVulnerabilityOf(int index) => Rotation[(index + (index >> 2)) & 3];
}
