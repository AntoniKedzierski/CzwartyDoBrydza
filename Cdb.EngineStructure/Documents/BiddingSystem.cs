namespace Cdb.Engine.Documents;

// A bidding system as it is written down: in the seed files, in the database and on the wire. Nothing here bids. The engine reads
// the same document as JSON, so the names and the order of the properties are part of the format.

public class BiddingSystem {

    public string SystemName { get; set; } = "";

    public List<Root> Roots { get; set; } = [];

    /// <summary>The rules the tree was last generated from. Null for a system written by hand.</summary>
    public List<SystemRule>? Generator { get; set; }
}


/// <summary>The two roots the engine needs are named "Otwarcia" and "Obrona".</summary>
public class Root {

    public string? Name { get; set; }

    public List<BidNode> Bids { get; set; } = [];
}
