using Cdb.Engine;
using System.Text.Json.Serialization;

namespace Cdb.Server.Contracts;

/// <summary>What the three people at a table are doing right now.</summary>
[JsonConverter(typeof(JsonStringEnumConverter<TrioPhase>))]
public enum TrioPhase {

    /// <summary>People join, choose the system of their bot and say they are ready.</summary>
    Lobby,

    /// <summary>Everybody enters the cards he was dealt.</summary>
    Cards,

    Auction,

    /// <summary>The deal is being played with real cards, and the table waits for the number of tricks.</summary>
    Play,

    Result
}

/// <summary>An outstanding invitation to a table for three.</summary>
public record TrioInvitation(Guid Id, Guid SessionId, Guid FromUserId, string FromName, Guid ToUserId, string ToName, int Rounds);

/// <summary>
/// One of those at the table. The bot is always the last one, has no account and appears once the game has started. Everywhere else
/// a player is named by his place in the list of these.
/// </summary>
/// <param name="Ready">Ready to start while in the lobby, done with entering cards after that.</param>
/// <param name="SystemName">What the bot bids with when it is his partner.</param>
/// <param name="Points">IMPs collected so far.</param>
public record TrioPlayer(Guid? UserId, string Name, bool IsHost, bool Connected, bool Ready, Guid? SystemId, string? SystemName, int Points);

/// <summary>Who sits where: <paramref name="Players"/> holds a player for north, east, south and west.</summary>
/// <param name="Lead">The card the bot leads, when it was the one to lead. Whoever takes its place has to play it.</param>
/// <param name="Moved">The player who changes places with the bot, null when the bot is the dummy already.</param>
public record TrioPlay(
    SimulationContract Contract,
    PlayerPosition Declarer,
    PlayerPosition Dummy,
    PlayerPosition Leader,
    SimulationCard? Lead,
    int? Moved,
    PlayerPosition? MovedTo,
    IReadOnlyList<int> Players);

/// <summary>What one player got for a deal, in IMPs: for the contract with the partner he bid with, for the play with the one he played with.</summary>
public record TrioPoints(int Auction, int Play);

/// <summary>
/// How a deal ended. The three scores are signed from north-south's point of view: what was really scored, what the contract was worth double
/// dummy, and par.
/// </summary>
public record TrioResult(
    SimulationDealResult Deal,
    int? Tricks,
    int? SolvedTricks,
    int Score,
    int SolvedScore,
    int ParScore,
    IReadOnlyList<string> ParContracts,
    IReadOnlyList<TrioPoints> Points);

/// <summary>A deal already scored, for the table of the whole game.</summary>
public record TrioRound(int Number, SimulationContract Contract, int? Tricks, IReadOnlyList<int> Points);

/// <summary>The deal on the table, as one player may see it.</summary>
/// <param name="Players">Who bids from north, east, south and west.</param>
/// <param name="Hand">The cards the player entered. During the play, those he plays with.</param>
/// <param name="Problem">Why his cards have to be looked at again.</param>
/// <param name="Bidding">Calls between two people are not explained, since the table does not know what they agreed.</param>
public record TrioDeal(
    int Number,
    PlayerPosition Dealer,
    Vulnerability Vulnerability,
    IReadOnlyList<int> Players,
    SimulationHand? Hand,
    string? Problem,
    IReadOnlyList<SimulationBid> Bidding,
    PlayerPosition? Waiting,
    PracticeLegalBids? Legal,
    string? Error,
    TrioPlay? Play,
    TrioResult? Result);

/// <summary>The whole table as one player may see it.</summary>
/// <param name="Version">Grows with every state sent, so that one overtaken on the way can be dropped.</param>
/// <param name="You">The place of the player in <paramref name="Players"/>.</param>
/// <param name="Invited">Who has not answered an invitation yet.</param>
public record TrioState(
    Guid SessionId,
    int Version,
    TrioPhase Phase,
    int Rounds,
    int You,
    IReadOnlyList<TrioPlayer> Players,
    IReadOnlyList<TrioInvitation> Invited,
    TrioDeal? Deal,
    IReadOnlyList<TrioRound> History);

/// <summary>The table is gone. Sent to everybody but the one who left it.</summary>
public record TrioEnded(Guid SessionId, string Message);
