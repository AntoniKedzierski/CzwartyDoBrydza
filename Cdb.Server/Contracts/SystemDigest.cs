using Cdb.Engine;

namespace Cdb.Server.Contracts;

/// <summary>What a system plays, short enough for a card: the openings that name it and everything else in sections.</summary>
/// <param name="Summary">One sentence, empty when the openings say nothing characteristic.</param>
/// <param name="Openings">The meaningful pass and the openings of one.</param>
public record SystemDigest(Guid SystemId, string Name, string Summary, IReadOnlyList<DigestCard> Openings, IReadOnlyList<DigestSection> Sections);


/// <param name="Tags">Conventions that need no more than their name.</param>
public record DigestSection(string Title, IReadOnlyList<DigestCard> Cards, IReadOnlyList<string> Tags);


/// <param name="Calls">Calls that mean the same, in auction order. Empty for an agreement written down by the author.</param>
/// <param name="Title">The convention of the calls, or the name of the agreement.</param>
/// <param name="Meanings">Alternatives: any one of them is enough to make the call.</param>
public record DigestCard(IReadOnlyList<DigestCall> Calls, string? Title, IReadOnlyList<string> Meanings);


public record DigestCall(BidType Type, BidColor Color, int? Value);
