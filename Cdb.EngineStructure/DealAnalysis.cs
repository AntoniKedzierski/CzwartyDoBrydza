namespace Cdb.Engine;

/// <summary><paramref name="Points"/> count short suits as well, <paramref name="PointsNt"/> are the high cards alone.</summary>
public sealed record HandSummary(int Points, int PointsNt, int Spades, int Hearts, int Diamonds, int Clubs);

/// <summary>High cards for a no-trump contract. For a suit one, points with short suits and the number of trumps.</summary>
public sealed record PairStrength(int Points, int? Trumps);

/// <summary>
/// What a deal was worth. Par is the result when nobody errs, scored from North-South's side. The last three are null without a
/// contract, and a difference is also null when that pair had nothing better to do.
/// </summary>
public sealed record DealAnalysis(
    PlayerPosition Dealer,
    Vulnerability Vulnerability,
    IReadOnlyList<TableCell> Cells,
    int ParScore,
    Pair? ParPair,
    ParContract? BestPar,
    IReadOnlyList<ParContract> ParContracts,
    PairBest? BestNorthSouth,
    PairBest? BestEastWest,
    BiddingDifference? DifferenceNorthSouth,
    BiddingDifference? DifferenceEastWest,
    PlayedContract? Played);

/// <param name="Level">The contract these tricks make, null under seven.</param>
/// <param name="Down">For the defending side: how far down it goes taking the contract away as cheaply as it can.</param>
public sealed record TableCell(PlayerPosition Declarer, BidColor Color, int Tricks, int? Level, int? Down);

/// <param name="Declarer">Null when either hand of the pair can play it.</param>
public sealed record ParContract(Pair Pair, PlayerPosition? Declarer, int Level, BidColor Color, int Tricks, int OverTricks, int UnderTricks, bool IsSacrifice, string Label);

/// <summary>The best one pair can do, scored for that pair. With <paramref name="IsDefence"/> the contract is the opponents'.</summary>
public sealed record PairBest(Pair Pair, PlayerPosition Declarer, int Level, BidColor Color, int Tricks, int Score, bool IsSacrifice, bool IsDefence, string Label);

/// <param name="Points">Negative for points lost.</param>
public sealed record BiddingDifference(Pair Pair, int Points, BiddingMiss Reason);

/// <param name="Score">Points to the declaring side.</param>
public sealed record PlayedContract(Pair Pair, PlayerPosition Declarer, int Level, BidColor Color, int Tricks, int Down, int Score);
