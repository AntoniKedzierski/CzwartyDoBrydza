using System.IO.Compression;
using Model.Bidding.AI;
using Model.Bidding.Bids;

namespace Cdb.EngineTests;

/// <summary>Small systems written inside a test, and the frozen seed systems.</summary>
public static class TestSystem {

    public static readonly string[] SeedNames = ["Naturalny", "WJ Jassem"];


    public static BidNode Node(string call, string? pts = null, string? s = null, string? h = null, string? d = null, string? c = null, string? after = null, Action<BidNode>? with = null, params BidNode[] next) {
        var bid = Notation.Call(call);
        var node = new BidNode {
            Type = bid.Type,
            Value = bid.Value,
            Color = bid.Color,
            Condition = $"{call} {pts}",
            PointsRange = Notation.Range(pts),
            SpadesCardRange = Notation.Range(s),
            HeartsCardRange = Notation.Range(h),
            DiamondsCardRange = Notation.Range(d),
            ClubsCardRange = Notation.Range(c),
            Interjections = [.. Notation.Calls(after ?? "").Select(Notation.Call)],
            NextBids = [.. next]
        };

        with?.Invoke(node);
        return node;
    }


    public static BiddingSystem Build(BidNode[] openings, params BidNode[] defences) {
        var system = new BiddingSystem {
            SystemName = "Test",
            Roots = [
                new Root { Name = BiddingSystem.OpeningsRootName, Bids = [.. openings] },
                new Root { Name = BiddingSystem.DefencesRootName, Bids = [.. defences] }
            ]
        };

        system.AssignParent();
        system.AssignContinuations();

        foreach (var node in system.AllNodes()) {
            node.OpenerBid = node.GetDepth() % 2 == 0;
        }

        return system;
    }


    public static string SeedJson(string name) {
        using var resource = typeof(TestSystem).Assembly.GetManifestResourceStream($"{name}.json.gz")!;
        using var reader = new StreamReader(new GZipStream(resource, CompressionMode.Decompress));
        return reader.ReadToEnd().ReplaceLineEndings("\n");
    }


    public static BiddingSystem Seed(string name) {
        var system = BiddingSystemJson.LoadSystem(SeedJson(name))!;
        system.AssignParent();
        system.AssignContinuations();
        return system;
    }
}
