using System.Text;
using System.Text.Json;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Dealing;

namespace Cdb.Engine;

internal sealed class LoadedSystem : IBiddingSystem {

    /// <summary>The document before the tree was marked. The marks are fields of the document too, so they must not leak into a dump.</summary>
    private readonly byte[] _document;

    public string Name { get; }

    public BiddingSystem Tree { get; }


    private LoadedSystem(BiddingSystem tree) {
        _document = Encoding.UTF8.GetBytes(BiddingSystemJson.DumpSystem(tree));
        Name = tree.SystemName;
        Tree = tree;

        tree.AssignParent();
        tree.AssignContinuations();

        // Model writes these two on every node it bids. Written up front, they never change under the engines sharing the tree.
        foreach (var node in tree.AllNodes()) {
            node.IsFromSystem = true;
            node.Explanation = node.Condition;
        }
    }


    public static LoadedSystem Load(string json) {
        BiddingSystem? tree;
        try {
            tree = BiddingSystemJson.LoadSystem(json);
        }
        catch (JsonException exception) {
            throw new EngineException(EngineError.InvalidSystem, $"The bidding system is not valid JSON: {exception.Message}", exception);
        }

        if (tree?.Roots == null || tree.Roots.Any(root => root?.Bids == null || !root.Bids.All(IsComplete))) {
            throw new EngineException(EngineError.InvalidSystem, "The bidding system has a null where a list of roots or bids belongs.");
        }

        foreach (var name in new[] { BiddingSystem.OpeningsRootName, BiddingSystem.DefencesRootName }) {
            if (tree.Roots.All(root => root.Name != name)) {
                throw new EngineException(EngineError.InvalidSystem, $"The bidding system has no root named '{name}'.");
            }
        }

        return new LoadedSystem(tree);
    }


    public string Dump(bool indented = false) {
        var json = Encoding.UTF8.GetString(_document);
        return indented ? BiddingSystemJson.DumpSystem(BiddingSystemJson.LoadSystem(json)!, indented: true) : json;
    }


    public SystemBid? FindOpening(Guid nodeId) => Tree.FindOpening(nodeId)?.ToSystemBid();

    public SystemBid? FindDefence(Guid nodeId) => Tree.FindDefence(nodeId)?.ToSystemBid();

    public bool HasConvention(string name) => BidsOf(name).Count > 0;


    /// <summary>A name without a letter or a digit would match every bid that has no convention at all.</summary>
    public HashSet<BidNode> BidsOf(string convention) {
        var key = ConventionDealer.Key(convention);
        return key.Length == 0 ? [] : ConventionDealer.NodesOf(Tree, key);
    }


    private static bool IsComplete(BidNode? node) {
        return node?.NextBids != null && node.Interjections != null && !node.Interjections.Contains(null!) && node.NextBids.All(IsComplete);
    }
}
