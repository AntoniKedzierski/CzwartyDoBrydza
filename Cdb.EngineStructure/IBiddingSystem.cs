namespace Cdb.Engine;

/// <summary>A bid as it is written in the system. <paramref name="Interjections"/> are the opponents' calls it applies after.</summary>
public sealed record SystemBid(Guid NodeId, Call Call, string? Condition, string? Convention, string? Description, IReadOnlyList<Call> Interjections);

/// <summary>A loaded system. It never changes, so any number of engines on any threads may share one.</summary>
public interface IBiddingSystem {

    string Name { get; }

    /// <summary>The system as it was loaded, in the JSON of the seed files. Indented is the form that goes into the repository.</summary>
    string Dump(bool indented = false);

    /// <summary>An opening of the system, null when there is none with this id.</summary>
    SystemBid? FindOpening(Guid nodeId);

    /// <summary>A defence that can be practised: switched on, answering named bids of the opponents and being a bid of its own.</summary>
    SystemBid? FindDefence(Guid nodeId);

    /// <summary>Case, spaces and punctuation of the name do not matter.</summary>
    bool HasConvention(string name);
}
