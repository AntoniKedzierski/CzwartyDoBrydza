using System.Text.Json.Serialization;

namespace Cdb.Engine.Documents;

public class Bid {

    public BidType Type { get; set; }

    public BidColor Color { get; set; }

    public int? Value { get; set; }

    public bool IsFromSystem { get; set; }

    public string? Explanation { get; set; }
}


/// <summary>A bid of the system, what it promises and what may follow it.</summary>
public class BidNode : Bid {

    /// <summary>Stable identity of the node, so clients can address one exact bid even when several share the same path.</summary>
    public Guid NodeId { get; set; } = Guid.NewGuid();

    public string? Description { get; set; }

    public string? Condition { get; set; }

    public string? Convention { get; set; }

    public NumberRange? PointsRange { get; set; }

    public NumberRange? SpadesCardRange { get; set; }

    public NumberRange? HeartsCardRange { get; set; }

    public NumberRange? DiamondsCardRange { get; set; }

    public NumberRange? ClubsCardRange { get; set; }

    public decimal? SpadesStops { get; set; }

    public decimal? HeartsStops { get; set; }

    public decimal? DiamondsStops { get; set; }

    public decimal? ClubsStops { get; set; }

    public string? ColorDistribution { get; set; }

    public int? Aces { get; set; }

    public int? Kings { get; set; }

    /// <summary>
    /// Per-card requirements. A missing card is unconstrained, <see langword="true"/> requires it and <see langword="false"/> excludes it.
    /// </summary>
    [JsonConverter(typeof(FigureRequirementsJsonConverter))]
    public Dictionary<Card, bool>? Figures { get; set; }

    public bool OpenerBid { get; set; }

    public bool SignOff { get; set; }

    public bool OneRoundForcing { get; set; }

    public bool GameForcing { get; set; }

    public bool AutomaticResponse { get; set; }

    public bool GoToOpenings { get; set; }

    public bool IsPreferred { get; set; }

    /// <summary>Which of the matching bids is chosen: 0 before everything else, a higher number later.</summary>
    public int Priority { get; set; }

    /// <summary>So artificial that partner has to alert it.</summary>
    public bool Alert { get; set; }

    /// <summary>Takes this bid, and with it everything below it, out of the simulation without deleting it. Children are not marked in turn.</summary>
    public bool IsDisabled { get; set; }

    /// <summary>The opponents' calls this bid applies after. Empty for a bid without an interjection.</summary>
    public List<Bid> Interjections { get; set; } = [];

    public List<BidNode> NextBids { get; set; } = [];

    public BiddingGoal RealizedGoal { get; set; }

    public string? AiSource { get; set; }

    /// <summary>The node whose children may follow this bid too. It has to be of the same player.</summary>
    public Guid? ContinuationNodeId { get; set; }

    public BidColor? OutputGameColor { get; set; }

    public BidColor? InputBidColor { get; set; }

    /// <summary>The bid looks for a contract above game.</summary>
    public bool TryPremiumContract { get; set; }

    public int? SlamConventionIndex { get; set; }

    /// <summary>Left from the times before <see cref="Interjections"/>. Old documents may carry it.</summary>
    public Bid? Interjection { get; set; }
}


public class NumberRange {

    public int? Lower { get; set; }

    public int? Upper { get; set; }
}


public enum BiddingGoal {
    None,
    Pass,
    Game,
    GameForcing,
    Premium,
    MinLoss,
    Penalty
}
