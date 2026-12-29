namespace Cdb.Engine.Documents;

// A bidding system as it is written down: in the seed files, in the database and on the wire. Nothing here bids. The engine reads
// the same document as JSON, so the names and the order of the properties are part of the format.

public class BiddingSystem {

    public string SystemName { get; set; } = "";

    public List<Root> Roots { get; set; } = [];

    /// <summary>The rules the tree was last generated from. Null for a system written by hand.</summary>
    public List<SystemRule>? Generator { get; set; }

    /// <summary>What the partners agreed besides the bids. Null when nothing was written down.</summary>
    public SystemDetails? Details { get; set; }
}


/// <summary>Agreements the tree has no place for, as the author wrote them. The engine carries them along and does not read them.</summary>
public class SystemDetails {

    /// <summary>One agreement per line. What stands before a colon names it.</summary>
    public string? Responses { get; set; }

    public string? Leads { get; set; }

    public string? Discards { get; set; }
}


/// <summary>The two roots the engine needs are named "Otwarcia" and "Obrona".</summary>
public class Root {

    public string? Name { get; set; }

    public List<BidNode> Bids { get; set; } = [];
}
