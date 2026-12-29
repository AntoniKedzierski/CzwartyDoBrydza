using System.Globalization;
using System.Text.RegularExpressions;
using Cdb.Engine;
using Cdb.Engine.Documents;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Reads the digest of a system off its tree: what the bids promise from their ranges of points and cards, the rest from the names of
/// conventions. Conditions and descriptions written in words are not read at all.
/// </summary>
public static partial class SystemDigestBuilder {

    private const string OpeningsRoot = "Otwarcia";

    private static readonly string[] Levels = ["dwóch", "trzech", "czterech", "pięciu", "sześciu", "siedmiu"];

    /// <summary>Entries of the convention field that say a bid is artificial or invented, without naming a convention.</summary>
    private static readonly HashSet<string> NotConventions = ["sztuczne", "offsystem"];

    private static readonly StringComparer Alphabet = StringComparer.Create(CultureInfo.GetCultureInfo("pl-PL"), ignoreCase: true);


    public static SystemDigest Build(Guid systemId, BiddingSystem system) {
        var nodes = system.Roots.SelectMany(root => Enabled(root.Bids)).ToList();
        var names = Spellings(nodes);
        var openings = system.Roots
            .Where(root => root.Name?.Trim() == OpeningsRoot)
            .SelectMany(root => root.Bids)
            .Where(bid => !bid.IsDisabled && bid.Interjections.Count == 0)
            .ToList();

        var sections = new List<DigestSection>();
        for (var level = 2; level <= 7; ++level) {
            sections.Add(new($"Otwarcia na wysokości {Levels[level - 2]}", Cards(openings.Where(bid => bid.Type == BidType.Submit && bid.Value == level), names), []));
        }

        sections.Add(new("Odpowiedzi", Lines(system.Details?.Responses).Select(Agreement).ToList(), []));

        // A name that already stands on the card of an opening is not repeated among the tags.
        var shown = Keys(openings);
        var doubles = Keys(nodes.Where(node => node.Type == BidType.Double)).Except(shown).ToHashSet();
        sections.Add(new("Kontry", [], Tags(doubles, names)));
        sections.Add(new("Konwencje", [], Tags(names.Keys.Except(shown).Except(doubles), names)));

        var cardPlay = new[] { ("Wist", system.Details?.Leads), ("Zrzutki", system.Details?.Discards) };
        sections.Add(new("Wist i zrzutki", cardPlay
            .Select(play => new DigestCard([], play.Item1, Lines(play.Item2)))
            .Where(card => card.Meanings.Count > 0)
            .ToList(), []));

        return new SystemDigest(
            systemId,
            system.SystemName,
            Summary(openings),
            Cards(openings.Where(bid => bid.Type == BidType.Pass || bid is { Type: BidType.Submit, Value: 1 }), names),
            sections.Where(section => section.Cards.Count + section.Tags.Count > 0).ToList());
    }


    /// <summary>
    /// One card for each call with all of its variants. Suits of one level that promise the same, each of itself, share a card.
    /// </summary>
    private static List<DigestCard> Cards(IEnumerable<BidNode> bids, IReadOnlyDictionary<string, string> names) {
        return bids
            .GroupBy(bid => new DigestCall(bid.Type, bid.Color, bid.Value))
            .Select(variants => new {
                Call = variants.Key,
                Title = string.Join(" / ", variants.Select(bid => ConventionKey(bid.Convention)).Where(key => key != "").Distinct().Select(key => names[key])),
                Meanings = HandWords.Describe(variants, variants.Key.Color),
                InAnySuit = HandWords.Describe(variants, variants.Key.Color, anySuit: true)
            })
            .Where(card => card.Title != "" || card.Meanings.Count > 0)
            .GroupBy(card => (card.Call.Value, IsNoTrump: card.Call.Color == BidColor.NoTrump, card.Title, string.Join('\n', card.InAnySuit)))
            .Select(same => same.OrderBy(card => card.Call.Color).ToList())
            .OrderBy(same => same[0].Call.Value ?? 0)
            .ThenBy(same => same[0].Call.Color)
            .Select(same => new DigestCard(
                same.Select(card => card.Call).ToList(),
                same[0].Title == "" ? null : same[0].Title,
                same.Count == 1 ? same[0].Meanings : same[0].InAnySuit))
            .ToList();
    }


    private static string Summary(IReadOnlyList<BidNode> openings) {
        List<BidNode> Of(BidColor color) => openings.Where(bid => bid.Type == BidType.Submit && bid.Value == 1 && bid.Color == color).ToList();
        static int Points(BidNode bid) => bid.PointsRange?.Lower ?? 0;

        var features = new List<string>();

        if (openings.Any(bid => bid.Type == BidType.Pass && Points(bid) >= 8)) {
            features.Add("silny pas");
        }

        var clubs = Of(BidColor.Clubs);
        if (clubs.Count > 0 && clubs.All(bid => Points(bid) >= 15)) {
            features.Add("silny trefl");
        }
        else if (clubs.Count > 1 && clubs.Any(bid => Points(bid) >= 15 && (bid.ClubsCardRange?.Lower ?? 0) < 3)) {
            features.Add("trefl wieloznaczny");
        }

        var hearts = Of(BidColor.Hearts).Select(bid => bid.HeartsCardRange?.Lower ?? 0);
        var spades = Of(BidColor.Spades).Select(bid => bid.SpadesCardRange?.Lower ?? 0);
        var majors = hearts.Concat(spades).DefaultIfEmpty().Min();
        if (majors is 4 or 5) {
            features.Add(majors == 5 ? "starsze od pięciu kart" : "starsze od czterech kart");
        }

        var noTrump = Of(BidColor.NoTrump);
        if (noTrump.Count > 0 && noTrump.All(bid => Points(bid) >= 15)) {
            features.Add("silne 1NT");
        }
        else if (noTrump.Count > 0 && noTrump.All(bid => bid.PointsRange?.Upper <= 14)) {
            features.Add(noTrump.All(bid => bid.PointsRange?.Upper <= 12) ? "mini 1NT" : "słabe 1NT");
        }

        if (openings.Any(bid => bid is { Type: BidType.Submit, Value: 2 } && bid.PointsRange?.Upper <= 12 && LongSuits(bid) > 1)) {
            features.Add("słabe dwukolorówki");
        }

        return Capitalized(string.Join(", ", features));
    }


    private static int LongSuits(BidNode bid) {
        NumberRange?[] suits = [bid.ClubsCardRange, bid.DiamondsCardRange, bid.HeartsCardRange, bid.SpadesCardRange];
        return suits.Count(suit => suit?.Lower >= 5);
    }


    /// <summary>A bid that is switched off takes everything below it out of play.</summary>
    private static IEnumerable<BidNode> Enabled(IEnumerable<BidNode> bids) {
        return bids.Where(bid => !bid.IsDisabled).SelectMany(bid => Enabled(bid.NextBids).Prepend(bid));
    }


    /// <summary>The key of every convention with its most common spelling.</summary>
    private static Dictionary<string, string> Spellings(IEnumerable<BidNode> nodes) {
        return nodes
            .Where(node => ConventionKey(node.Convention) != "")
            .GroupBy(node => ConventionKey(node.Convention))
            .ToDictionary(
                convention => convention.Key,
                convention => Capitalized(convention.GroupBy(node => Clean(node.Convention)).MaxBy(spelling => spelling.Count())!.Key));
    }


    private static HashSet<string> Keys(IEnumerable<BidNode> nodes) => nodes.Select(node => ConventionKey(node.Convention)).Where(key => key != "").ToHashSet();


    private static List<string> Tags(IEnumerable<string> keys, IReadOnlyDictionary<string, string> names) {
        return keys.Where(key => !NotConventions.Contains(key)).Select(key => names[key]).Order(Alphabet).ToList();
    }


    /// <summary>The rule of the engine: "Cue-bid", "cue bid" and "Cue bid." are one convention.</summary>
    private static string ConventionKey(string? name) => string.Concat((name ?? "").Where(char.IsLetterOrDigit)).ToLowerInvariant();


    private static DigestCard Agreement(string line) {
        var colon = line.IndexOf(':');
        return colon > 0 && Clean(line[(colon + 1)..]) is { Length: > 0 } meaning ? new([], Clean(line[..colon]), [meaning]) : new([], null, [line]);
    }


    private static List<string> Lines(string? text) => (text ?? "").Split('\n').Select(Clean).Where(line => line != "").ToList();


    private static string Clean(string? text) => Whitespace().Replace(text ?? "", " ").Trim().TrimEnd('.');


    private static string Capitalized(string text) => text == "" ? "" : char.ToUpper(text[0], CultureInfo.InvariantCulture) + text[1..];


    [GeneratedRegex(@"\s+")]
    private static partial Regex Whitespace();
}
