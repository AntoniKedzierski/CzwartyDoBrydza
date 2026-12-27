namespace Cdb.Engine;

/// <summary>A call of the engine. <paramref name="NodeId"/> names the bid of the system it is, and is null for a natural one.</summary>
public sealed record CallDecision(Call Call, Guid? NodeId, string? Convention, string? Explanation) {

    public bool IsFromSystem => NodeId != null;
}

/// <summary>A deal bid out by the engine in every seat. <paramref name="Error"/> says why the auction stopped short, if it did.</summary>
public sealed record BiddingResult(IReadOnlyList<CallDecision> Calls, Contract? Contract, string? Error);

/// <summary>What a call made by a person means in the system.</summary>
public sealed record CallMeaning(bool IsFromSystem, string Explanation);

/// <summary>
/// A bid that cannot be true of the hand behind it. <paramref name="Promised"/> is what the system says it shows, null when the
/// system does not have it there, and <paramref name="Suggested"/> is what the engine would have said, null when it had no answer.
/// </summary>
public sealed record CallWarning(string? Promised, CallDecision? Suggested);
