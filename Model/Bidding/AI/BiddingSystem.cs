using Model.Bidding.AI.Engine;
using Model.Bidding.Bids;
using Model.Bidding.Generator;
using Model.Enums;
using Newtonsoft.Json;

namespace Model.Bidding.AI;

public class BiddingSystem {

    public const string OpeningsRootName = "Otwarcia";
    public const string DefencesRootName = "Obrona";

    public string SystemName { get; set; } = "";

    public List<Root> Roots { get; set; } = [];

    /// <summary>Reguły, z których drzewo zostało ostatnio wygenerowane. Puste dla systemu pisanego ręcznie.</summary>
    public List<SystemRule>? Generator { get; set; }

    [JsonConstructor]
    public BiddingSystem() {
    }

    public BiddingSystem(string filePath) {
        LoadSystem(filePath);
        AssignParent();
    }

    public void LoadSystem(string filePath) {
        using var file = File.OpenText(filePath);
        using var reader = new JsonTextReader(file);

        var loadedSystem = new JsonSerializer().Deserialize<BiddingSystem>(reader)!;

        SystemName = loadedSystem.SystemName;
        Roots = loadedSystem.Roots;
    }


    public void AssignParent() {
        foreach (var root in Roots) {
            root.AssignParent();
        }
    }


    /// <summary>
    /// Wiąże przejścia: każdemu węzłowi z <see cref="BidNode.ContinuationNodeId"/> podstawia odzywkę o tym identyfikatorze.
    /// </summary>
    /// <remarks>
    /// Robione po wczytaniu, tak samo jak <see cref="AssignParent"/> - z tego samego powodu: przejście wskazuje w bok
    /// drzewa, więc w serializacji jest samym identyfikatorem, a obiektem staje się dopiero tutaj. Wskazanie w próżnię
    /// (cel został skasowany) zostawia <c>null</c> i nie jest błędem - identyfikator zostaje, żeby dało się go zobaczyć
    /// i poprawić w edytorze.
    /// </remarks>
    public void AssignContinuations() {
        var byNodeId = AllNodes().GroupBy(node => node.NodeId).ToDictionary(group => group.Key, group => group.First());

        foreach (var node in AllNodes()) {
            node.Continuation = node.ContinuationNodeId is Guid target && byNodeId.TryGetValue(target, out var found) ? found : null;
        }
    }


    /// <summary>Każda odzywka systemu, ze wszystkich korzeni i z każdej głębokości.</summary>
    public IEnumerable<BidNode> AllNodes() {
        foreach (var root in Roots) {
            foreach (var node in root.Bids.SelectMany(Descend)) {
                yield return node;
            }
        }
    }


    private static IEnumerable<BidNode> Descend(BidNode node) {
        yield return node;

        foreach (var descendant in node.NextBids.SelectMany(Descend)) {
            yield return descendant;
        }
    }


    public SystemBranch CreateOwnBranch(BidNode ownBid, Hand hand, Auction auction, PlayerPosition position) {
        return new SystemBranch(this, ownBid, hand, auction, position, partnerOpened: false);
    }


    public List<SystemBranch> CreatePartnerBranches(InterruptedBid partnerBid, Hand hand, Auction auction, PlayerPosition position) {
        return GetSequenceHeads([partnerBid])
            .Select(e => new SystemBranch(this, e, hand, auction, position, partnerOpened: true))
            .ToList();
    }


    public List<BidNode> GetSequenceHeads(List<InterruptedBid> bidSequence) {
        var children = Openings()!.Bids.Concat(Defences()!.Bids).ToList();

        for (int i = 0; i < bidSequence.Count - 1; ++i) {
            // Odzwyki pasujące na tym poziomie.
            var matchingBids = GetMatchingBids(children, bidSequence[i]);

            // Bierzemy ich dzieci.
            children = GetChildren(matchingBids);
        }

        // Logika analogiczna do GetMatchingChildren.
        var lastBid = bidSequence.Last();
        return GetMatchingBids(children, lastBid);
    }


    public List<BidNode> GetMatchingBids(List<BidNode> bidCollection, InterruptedBid lookup) {
        if (bidCollection.Count == 0) {
            return [];
        }

        var matchingBids = bidCollection
            .Where(e => e.Equals(lookup))
            .Where(e => !e.IsDisabled)
            .ToList();

        // Węzeł ze ścieżki zamiast odzywki z licytacji - nie niesie jednego wtrącenia, tylko listę. Pasują węzły, do których
        // prowadzi którekolwiek z jego wtrąceń, czyli te, na które trafiłaby każda licytacja prowadząca do tego węzła.
        if (lookup is BidNode node && node.HasInterjections) {
            return node.Interjections
                .SelectMany(interjection => BidNode.FilterByInterjection(matchingBids, interjection))
                .Distinct()
                .ToList();
        }

        // Wyjęcie pasujących odzywek względem wtrącenia.
        return BidNode.FilterByInterjection(matchingBids, lookup.Interjection);
    }


    public List<BidNode> GetNextBids(List<InterruptedBid> bidSequence) {
        var sequence = GetSequenceHeads(bidSequence);
        return sequence.SelectMany(e => e.GetNextBids()).ToList();
    }


    public List<BidNode> GetChildren(List<BidNode> parentNodes) => parentNodes
        .SelectMany(e => e.GetNextBids())
        .ToList();


    public IEnumerable<BidNode> GetOpenings(Bid bid) {
        var bids = Openings()?.Bids ?? [];
        foreach (var child in bids) {
            if (child.IsDisabled) {
                continue;
            }

            if (child.Matches(bid)) {
                yield return child;
            }
        }
    }


    public Root Openings() {
        return OpeningsOrNull() ?? throw new InvalidOperationException("The bidding system has no openings root.");
    }


    public Root? OpeningsOrNull() {
        return Roots.FirstOrDefault(e => e.Name == OpeningsRootName);
    }


    public Root? Defences() {
        return Roots.FirstOrDefault(e => e.Name == DefencesRootName);
    }


    public BidNode? FindOpening(Guid? nodeId) {
        return nodeId == null ? null : OpeningsOrNull()?.Bids.FirstOrDefault(node => node.NodeId == nodeId.Value);
    }


    /// <summary>
    /// A defence that can be practised: a bid of the defences root the engine actually makes, i.e. a switched-on one that names
    /// the opponents' bids it answers. A bid there without them is never picked - the engine chooses a defence by the bid that was
    /// just made - and one sending the player to the openings is an opening, not a defence. The client lists by the same rule.
    /// </summary>
    public BidNode? FindDefence(Guid? nodeId) {
        return nodeId == null
            ? null
            : Defences()?.Bids.FirstOrDefault(node => node.NodeId == nodeId.Value && !node.IsDisabled && !node.GoToOpenings && node.HasInterjections);
    }
}
