using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Enums;
using Model.Helpers;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace Model.Bidding.Generator;

public record GeneratorConflict(Guid NodeId, string Path);

/// <summary>
/// Buduje drzewo systemu z reguł: otwarcia i wejścia w obronie na pierwszym poziomie, odpowiedzi na drugim. Dalej licytuje bilans.
/// </summary>
/// <remarks>
/// Identyfikatory odzywek wynikają z reguły i miejsca w drzewie, więc to samo drzewo wygenerowane drugi raz jest identyczne -
/// na tym opiera się rozpoznanie zmian wprowadzonych ręcznie.
/// </remarks>
public static class SystemGenerator {

    private static readonly CardColor[] Suits = [CardColor.Clubs, CardColor.Diamonds, CardColor.Hearts, CardColor.Spades];

    /// <summary>Najwyższy poziom otwarć i wtrąceń przeciwnika, które generator rozważa.</summary>
    private const int MaxContextLevel = 3;

    private sealed record Context(Guid ParentId, bool Opener, Bid? Last, Bid? Partner, Bid? Opponent, Bid? Previous);


    public static BiddingSystem Generate(string systemName, List<SystemRule> rules) {
        var ordered = rules.OrderBy(e => e.Priority).ToList();

        var openings = Nodes(ordered.Where(e => e.Section == RuleSection.Opening), new Context(Guid.Empty, true, null, null, null, null), null);
        foreach (var node in openings) {
            node.NextBids = Responses(ordered, node, null);
        }

        var defences = new List<BidNode>();
        foreach (var opening in Candidates(null, false)) {
            var context = new Context(Id(opening), true, opening, null, opening, opening);
            foreach (var node in Nodes(ordered.Where(e => e.Section == RuleSection.Defence && Matches(e.After, opening)), context, opening)) {
                node.NextBids = Responses(ordered, node, opening);
                defences.Add(node);
            }
        }

        var system = new BiddingSystem {
            SystemName = systemName,
            Generator = rules,
            Roots = [
                new Root { Name = BiddingSystem.OpeningsRootName, Bids = Sorted(openings) },
                new Root { Name = BiddingSystem.DefencesRootName, Bids = Sorted(Compact(defences)) }
            ]
        };

        system.AssignParent();
        return system;
    }


    /// <summary>
    /// Generuje drzewo z nowych reguł, zachowując zmiany wprowadzone w drzewie ręcznie. Zmiana ręczna ustępuje regule tylko
    /// wtedy, gdy nowe reguły zmieniają tę samą odzywkę - takie odzywki trafiają do <paramref name="conflicts"/>.
    /// </summary>
    public static BiddingSystem Regenerate(BiddingSystem current, List<SystemRule> rules, out List<GeneratorConflict> conflicts) {
        current.AssignParent();

        var previous = Index(Generate(current.SystemName, current.Generator ?? []));
        var result = Generate(current.SystemName, rules);
        var next = Index(result);
        var own = Index(current);

        bool UserChanged(Guid id) => previous.TryGetValue(id, out var before) && (!own.TryGetValue(id, out var mine) || Fingerprint(mine) != Fingerprint(before));
        bool RulesChanged(Guid id) => previous.TryGetValue(id, out var before) != next.TryGetValue(id, out var after) || before != null && Fingerprint(before) != Fingerprint(after!);

        conflicts = previous.Keys
            .Where(id => UserChanged(id) && RulesChanged(id))
            .Select(id => Conflict(own.GetValueOrDefault(id) ?? previous[id]))
            .ToList();

        var added = current.Roots.Where(IsGenerated).SelectMany(root => Added(root.Name!, null, root.Bids, previous)).ToList();

        List<BidNode> Merge(string rootName, Guid? parentId, List<BidNode> nodes) {
            var merged = new List<BidNode>();
            foreach (var node in nodes) {
                var kept = node;
                if (UserChanged(node.NodeId) && !RulesChanged(node.NodeId)) {
                    if (!own.TryGetValue(node.NodeId, out var mine)) {
                        continue;
                    }
                    kept = mine;
                }

                kept.NextBids = Merge(rootName, node.NodeId, node.NextBids);
                merged.Add(kept);
            }

            merged.AddRange(added.Where(e => e.Root == rootName && e.ParentId == parentId).Select(e => e.Node));
            return merged;
        }

        foreach (var root in result.Roots) {
            root.Bids = Merge(root.Name!, null, root.Bids);
        }

        var remaining = Index(result);
        conflicts.AddRange(added.Where(e => e.ParentId != null && !remaining.ContainsKey(e.ParentId.Value)).Select(e => Conflict(e.Node)));

        result.Roots.AddRange(current.Roots.Where(root => !IsGenerated(root)));
        result.AssignParent();
        return result;
    }


    private static List<BidNode> Responses(List<SystemRule> rules, BidNode partner, Bid? opponentOpening) {
        var afterDefence = opponentOpening != null;
        var last = partner.Type == BidType.Submit ? partner : opponentOpening;
        var applicable = rules.Where(e => e.AfterDefence == afterDefence && Matches(e.After, partner)).ToList();

        var plain = Nodes(applicable.Where(e => e.Section == RuleSection.Response), new Context(partner.NodeId, false, last, partner, opponentOpening, null), null);

        var interjected = new List<BidNode>();
        foreach (var interjection in Candidates(last, partner.Type == BidType.Submit)) {
            var submitted = interjection.Type == BidType.Submit;
            var context = new Context(partner.NodeId, false, submitted ? interjection : last, partner, submitted ? interjection : opponentOpening, interjection);

            interjected.AddRange(Nodes(applicable.Where(e => e.Section == RuleSection.InterjectedResponse && Matches(e.Interjection, interjection)), context, interjection));
        }

        return Sorted([.. Compact(interjected), .. plain]);
    }


    private static List<BidNode> Nodes(IEnumerable<SystemRule> rules, Context context, Bid? interjection) {
        return rules.SelectMany(rule => Expand(rule.Bid, context).Select(bid => Create(rule, bid, context, interjection))).ToList();
    }


    private static IEnumerable<Bid> Expand(RuleBid pattern, Context context) {
        var partnerSuit = SuitOf(context.Partner);
        var opponentSuit = SuitOf(context.Opponent);

        switch (pattern.Kind) {
            case RuleBidKind.Suit:
                foreach (var suit in Suits.Where(e => InSet(pattern.Suits, e) && e != partnerSuit && e != opponentSuit)) {
                    var lowest = Lowest(context.Last, suit.ToBidColor());
                    var level = pattern.Level ?? lowest + (pattern.Jump ? 1 : 0);
                    if (level <= 7 && (pattern.Jump ? level > lowest : level == lowest)) {
                        yield return Submit(level, suit.ToBidColor());
                    }
                }
                break;

            case RuleBidKind.NoTrump:
                var noTrumpLevel = pattern.Level ?? Lowest(context.Last, BidColor.NoTrump);
                if (noTrumpLevel <= 7 && noTrumpLevel >= Lowest(context.Last, BidColor.NoTrump)) {
                    yield return Submit(noTrumpLevel, BidColor.NoTrump);
                }
                break;

            case RuleBidKind.Raise:
                if (partnerSuit is CardColor raised) {
                    var raiseLevel = pattern.Level ?? (raised.IsMajor() ? 4 : 5);
                    if (raiseLevel <= 7 && raiseLevel >= Lowest(context.Last, raised.ToBidColor())) {
                        yield return Submit(raiseLevel, raised.ToBidColor());
                    }
                }
                break;

            case RuleBidKind.Double:
                if (context.Previous?.Type == BidType.Submit) {
                    yield return new Bid { Type = BidType.Double };
                }
                break;

            case RuleBidKind.Redouble:
                if (context.Previous?.Type == BidType.Double) {
                    yield return new Bid { Type = BidType.Redouble };
                }
                break;
        }
    }


    private static BidNode Create(SystemRule rule, Bid bid, Context context, Bid? interjection) {
        var bidSuit = SuitOf(bid);
        var partnerSuit = SuitOf(context.Partner);
        var opponentSuit = SuitOf(context.Opponent);

        var node = new BidNode {
            NodeId = Id(context.ParentId, rule.RuleId, bid, interjection),
            Type = bid.Type,
            Color = bid.Color,
            Value = bid.Value,
            OpenerBid = context.Opener,
            Priority = rule.Priority * 10 + (rule.HigherFirst && bidSuit != null ? 4 - (int)bid.Color : 0),
            PointsRange = Copy(rule.PointsRange),
            OneRoundForcing = rule.OneRoundForcing,
            GameForcing = rule.GameForcing,
            SignOff = rule.SignOff,
            OutputGameColor = rule.SettlesColor && bid.Type == BidType.Submit ? bid.Color : null,
            Interjections = interjection == null ? [] : [interjection]
        };

        foreach (var suit in Suits) {
            var range = suit == bidSuit ? rule.BidSuitRange : null;
            range ??= suit == partnerSuit ? rule.PartnerSuitRange : null;
            range ??= suit == opponentSuit ? rule.OpponentSuitRange : null;
            SetSuitRange(node, suit, Copy(range ?? rule.OtherSuitsRange));
        }

        if (rule.OpponentStops != null && opponentSuit != null) {
            SetStops(node, opponentSuit.Value, rule.OpponentStops);
        }

        node.Condition = Describe(rule, node, bidSuit, opponentSuit);
        return node;
    }


    private static string Describe(SystemRule rule, BidNode node, CardColor? bidSuit, CardColor? opponentSuit) {
        if (!string.IsNullOrWhiteSpace(rule.Condition)) {
            return rule.Condition.Replace("{kolor}", bidSuit == null ? "" : Genitive(bidSuit.Value));
        }

        var parts = new List<string>();
        if (node.PointsRange != null) {
            parts.Add($"{Format(node.PointsRange)} PC");
        }

        var ranges = Suits.ToDictionary(e => e, e => SuitRange(node, e));
        if (ranges.Values.All(e => e?.Upper == 4 && (e.Lower ?? 0) == 0)) {
            parts.Add("brak piątki");
        }
        else {
            parts.AddRange(Enumerable.Reverse(Suits).Where(e => ranges[e] != null).Select(e => $"{Format(ranges[e]!)} {Genitive(e)}"));
        }

        if (rule.OpponentStops != null && opponentSuit != null) {
            parts.Add(rule.OpponentStops == 0 ? $"bez zatrzymania w {Locative(opponentSuit.Value)}" : $"zatrzymanie w {Locative(opponentSuit.Value)}");
        }

        if (rule.GameForcing) {
            parts.Add("forsujące do końcówki");
        }
        else if (rule.OneRoundForcing) {
            parts.Add("forsujące");
        }

        if (rule.SignOff) {
            parts.Add("do gry");
        }

        var text = string.Join(", ", parts);
        return text.Length == 0 ? "" : char.ToUpper(text[0]) + text[1..] + ".";
    }


    private static string Format(NumberRange range) {
        if (range.Upper == null) {
            return $"{range.Lower ?? 0}+";
        }

        return range.Lower == range.Upper ? $"dokładnie {range.Lower}" : $"{range.Lower ?? 0}-{range.Upper}";
    }


    private static string Genitive(CardColor color) => color switch {
        CardColor.Clubs => "trefli",
        CardColor.Diamonds => "kar",
        CardColor.Hearts => "kierów",
        _ => "pików"
    };


    private static string Locative(CardColor color) => color switch {
        CardColor.Clubs => "treflach",
        CardColor.Diamonds => "karach",
        CardColor.Hearts => "kierach",
        _ => "pikach"
    };


    private static IEnumerable<Bid> Candidates(Bid? last, bool withDouble) {
        for (var level = 1; level <= MaxContextLevel; ++level) {
            foreach (var color in new[] { BidColor.Clubs, BidColor.Diamonds, BidColor.Hearts, BidColor.Spades, BidColor.NoTrump }) {
                if (level >= Lowest(last, color)) {
                    yield return Submit(level, color);
                }
            }
        }

        if (withDouble) {
            yield return new Bid { Type = BidType.Double };
        }
    }


    private static bool Matches(RuleBid? pattern, Bid bid) => pattern?.Kind switch {
        null => true,
        RuleBidKind.Suit => SuitOf(bid) is CardColor suit && InSet(pattern.Suits, suit) && (pattern.Level == null || pattern.Level == bid.Value),
        RuleBidKind.NoTrump => bid.Type == BidType.Submit && bid.Color == BidColor.NoTrump && (pattern.Level == null || pattern.Level == bid.Value),
        RuleBidKind.Double => bid.Type == BidType.Double,
        RuleBidKind.Redouble => bid.Type == BidType.Redouble,
        _ => false
    };


    private static bool InSet(SuitSet set, CardColor suit) => set switch {
        SuitSet.Any => true,
        SuitSet.Majors => suit.IsMajor(),
        SuitSet.Minors => !suit.IsMajor(),
        SuitSet.Clubs => suit == CardColor.Clubs,
        SuitSet.Diamonds => suit == CardColor.Diamonds,
        SuitSet.Hearts => suit == CardColor.Hearts,
        _ => suit == CardColor.Spades
    };


    private static int Lowest(Bid? last, BidColor color) {
        if (last?.Value == null) {
            return 1;
        }

        return color > last.Color ? last.Value.Value : last.Value.Value + 1;
    }


    private static CardColor? SuitOf(Bid? bid) {
        return bid?.Type == BidType.Submit && bid.Color is not (BidColor.NoTrump or BidColor.NoColor) ? bid.Color.ToCardColor() : null;
    }


    private static Bid Submit(int level, BidColor color) => new() { Type = BidType.Submit, Value = level, Color = color };


    private static NumberRange? Copy(NumberRange? range) => range == null || range.Lower == null && range.Upper == null ? null : new NumberRange(range);


    private static NumberRange? SuitRange(BidNode node, CardColor suit) => suit switch {
        CardColor.Clubs => node.ClubsCardRange,
        CardColor.Diamonds => node.DiamondsCardRange,
        CardColor.Hearts => node.HeartsCardRange,
        _ => node.SpadesCardRange
    };


    private static void SetSuitRange(BidNode node, CardColor suit, NumberRange? range) {
        switch (suit) {
            case CardColor.Clubs: node.ClubsCardRange = range; break;
            case CardColor.Diamonds: node.DiamondsCardRange = range; break;
            case CardColor.Hearts: node.HeartsCardRange = range; break;
            default: node.SpadesCardRange = range; break;
        }
    }


    private static void SetStops(BidNode node, CardColor suit, decimal? stops) {
        switch (suit) {
            case CardColor.Clubs: node.ClubsStops = stops; break;
            case CardColor.Diamonds: node.DiamondsStops = stops; break;
            case CardColor.Hearts: node.HeartsStops = stops; break;
            default: node.SpadesStops = stops; break;
        }
    }


    /// <summary>Odzywki różniące się tylko wtrąceniem - razem z tym, co pod nimi - stają się jedną odzywką z listą wtrąceń.</summary>
    private static List<BidNode> Compact(List<BidNode> nodes) {
        var compacted = new Dictionary<string, BidNode>();
        foreach (var node in nodes) {
            var key = Core(node) + Children(node);
            if (compacted.TryGetValue(key, out var same)) {
                same.Interjections.AddRange(node.Interjections);
            }
            else {
                compacted.Add(key, node);
            }
        }

        return compacted.Values.ToList();
    }


    private static string Children(BidNode node) => "[" + string.Join(";", node.NextBids.Select(e => Fingerprint(e) + Children(e))) + "]";


    private static List<BidNode> Sorted(IEnumerable<BidNode> nodes) => nodes
        .OrderBy(e => e.HasInterjections ? 0 : 1)
        .ThenBy(e => e)
        .ThenBy(e => e.Priority)
        .ToList();


    private static Guid Id(params object?[] parts) => new(MD5.HashData(Encoding.UTF8.GetBytes(string.Join('|', parts))));


    private static bool IsGenerated(Root root) => root.Name is BiddingSystem.OpeningsRootName or BiddingSystem.DefencesRootName;


    private static Dictionary<Guid, BidNode> Index(BiddingSystem system) => system.Roots
        .Where(IsGenerated)
        .SelectMany(root => root.Bids.SelectMany(Descend))
        .GroupBy(e => e.NodeId)
        .ToDictionary(e => e.Key, e => e.First());


    private static IEnumerable<BidNode> Descend(BidNode node) => node.NextBids.SelectMany(Descend).Prepend(node);


    private static IEnumerable<(string Root, Guid? ParentId, BidNode Node)> Added(string root, Guid? parentId, List<BidNode> nodes, Dictionary<Guid, BidNode> generated) {
        foreach (var node in nodes) {
            if (!generated.ContainsKey(node.NodeId)) {
                yield return (root, parentId, node);
                continue;
            }

            foreach (var descendant in Added(root, node.NodeId, node.NextBids, generated)) {
                yield return descendant;
            }
        }
    }


    private static GeneratorConflict Conflict(BidNode node) {
        return new GeneratorConflict(node.NodeId, string.Join(" ", node.GetPath().Select(e => e.HasInterjections ? $"({string.Join("/", e.Interjections)}) {e}" : e.ToString())));
    }


    /// <summary>Treść odzywki bez jej miejsca w drzewie i bez wtrąceń.</summary>
    private static string Core(BidNode node) => string.Join('|',
        node.Type, node.Color, node.Value, node.Condition ?? "", node.Description ?? "", node.Convention ?? "",
        Key(node.PointsRange), Key(node.SpadesCardRange), Key(node.HeartsCardRange), Key(node.DiamondsCardRange), Key(node.ClubsCardRange),
        Key(node.SpadesStops), Key(node.HeartsStops), Key(node.DiamondsStops), Key(node.ClubsStops),
        node.ColorDistribution ?? "", node.Aces, node.Kings,
        string.Join(',', (node.Figures ?? []).OrderBy(e => e.Key.Color).ThenBy(e => e.Key.Value).Select(e => $"{e.Key.Color}{e.Key.Value}{e.Value}")),
        node.OpenerBid, node.SignOff, node.OneRoundForcing, node.GameForcing, node.AutomaticResponse, node.GoToOpenings, node.IsPreferred,
        node.Priority, node.Alert, node.IsDisabled, node.ContinuationNodeId, node.OutputGameColor, node.InputBidColor, node.TryPremiumContract,
        node.SlamConventionIndex);


    private static string Fingerprint(BidNode node) => Core(node) + "|" + string.Join(',', node.Interjections.Select(e => e.ToString()).Order());


    private static string Key(NumberRange? range) => range?.Lower == null && range?.Upper == null ? "" : $"{range.Lower}-{range.Upper}";


    private static string Key(decimal? stops) => stops?.ToString("0.##", CultureInfo.InvariantCulture) ?? "";
}
