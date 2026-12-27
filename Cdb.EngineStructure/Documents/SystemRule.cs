using System.Text.Json.Serialization;

namespace Cdb.Engine.Documents;

/// <summary>One rule of the generator. It unfolds into as many bids of the tree as its pattern covers colors and situations.</summary>
public class SystemRule {

    public Guid RuleId { get; set; } = Guid.NewGuid();

    public RuleSection Section { get; set; }

    /// <summary>0 before everything else, a higher number later.</summary>
    public int Priority { get; set; }

    /// <summary>The bid the rule answers: partner's in responses, the opponents' in defences. Null for openings.</summary>
    public RuleBid? After { get; set; }

    /// <summary>A response to partner's defence and not to an opening.</summary>
    public bool AfterDefence { get; set; }

    /// <summary>The opponents' call, only in responses after an interjection.</summary>
    public RuleBid? Interjection { get; set; }

    public RuleBid Bid { get; set; } = new();

    public NumberRange? PointsRange { get; set; }

    public NumberRange? BidSuitRange { get; set; }

    public NumberRange? PartnerSuitRange { get; set; }

    public NumberRange? OpponentSuitRange { get; set; }

    /// <summary>Every suit that none of the ranges above describes.</summary>
    public NumberRange? OtherSuitsRange { get; set; }

    public decimal? OpponentStops { get; set; }

    /// <summary>With several matching suits the higher one is chosen, not the lowest.</summary>
    public bool HigherFirst { get; set; }

    public bool OneRoundForcing { get; set; }

    public bool GameForcing { get; set; }

    public bool SignOff { get; set; }

    /// <summary>The bid settles the suit, and the natural bidding after it heads for game there.</summary>
    public bool SettlesColor { get; set; }

    /// <summary>Meaning of the bid. When empty it is put together from the conditions. <c>{kolor}</c> becomes the name of the suit.</summary>
    public string? Condition { get; set; }
}


/// <summary>
/// Pattern of a bid. A suit without a jump stands at the lowest level possible, with one it stands higher, by one level unless told
/// otherwise. A raise without a level goes to game.
/// </summary>
public class RuleBid {

    public RuleBidKind Kind { get; set; }

    public int? Level { get; set; }

    public SuitSet Suits { get; set; }

    public bool Jump { get; set; }
}


[JsonConverter(typeof(JsonStringEnumConverter<RuleSection>))]
public enum RuleSection {
    Opening,
    Response,
    Defence,
    InterjectedResponse
}


[JsonConverter(typeof(JsonStringEnumConverter<RuleBidKind>))]
public enum RuleBidKind {
    Suit,
    NoTrump,
    Raise,
    Double,
    Redouble
}


[JsonConverter(typeof(JsonStringEnumConverter<SuitSet>))]
public enum SuitSet {
    Any,
    Majors,
    Minors,
    Clubs,
    Diamonds,
    Hearts,
    Spades
}
