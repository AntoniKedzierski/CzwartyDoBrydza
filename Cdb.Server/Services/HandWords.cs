using Cdb.Engine;
using Cdb.Engine.Documents;

namespace Cdb.Server.Services;

/// <summary>
/// Puts into words what a bid promises. Only the ranges of points and cards count: what the author wrote beside them is never read, and
/// whatever only says what the hand does not have is left out.
/// </summary>
public static class HandWords {

    private const int Clubs = 0, Diamonds = 1, Hearts = 2, Spades = 3;

    private static readonly int[] Majors = [Hearts, Spades];

    private static readonly int[] Minors = [Clubs, Diamonds];

    private static readonly (string One, string Few, string Many, string In)[] Suits = [
        ("trefl", "trefle", "trefli", "treflach"),
        ("karo", "karo", "karo", "karach"),
        ("kier", "kiery", "kierów", "kierach"),
        ("pik", "piki", "pików", "pikach")
    ];


    /// <summary>The alternatives a bid with several variants stands for, in the order of the variants.</summary>
    /// <param name="anySuit">Leaves out the name of the suit of the bid, so that bids promising the same of their own suits read the same.</param>
    public static List<string> Describe(IEnumerable<BidNode> variants, BidColor color, bool anySuit = false) {
        int? own = color is >= BidColor.Clubs and <= BidColor.Spades ? color - BidColor.Clubs : null;
        var hands = variants.Select(bid => new Hand(bid, own)).ToList();
        hands = hands.Where((hand, index) => !hands.Where((other, at) => at != index && hand.IsWithin(other) && (at < index || !other.IsWithin(hand))).Any()).ToList();

        var lines = new List<(Range Points, string Shape)>();
        foreach (var same in hands.GroupBy(hand => (hand.Points, hand.Kind))) {
            var shapes = same.Key.Kind switch {
                Kind.Exact => [Layouts(same.Select(hand => hand.Layout).Distinct().ToList())],
                Kind.Balanced => same.Select(hand => Balanced(hand, anySuit ? own : null)),
                _ => Promises([.. same], anySuit ? own : null)
            };

            foreach (var shape in shapes) {
                var touching = lines.FindIndex(line => line.Shape == shape && line.Points.Touches(same.Key.Points));
                if (touching < 0) {
                    lines.Add((same.Key.Points, shape));
                }
                else {
                    lines[touching] = (lines[touching].Points.With(same.Key.Points), shape);
                }
            }
        }

        return lines.Select(line => Join(", ", Points(line.Points), line.Shape)).Where(line => line != "").ToList();
    }


    private static string Points(Range points) => (points.Lower, points.Upper) switch {
        (0, >= Hand.MaxPoints) => "",
        (_, >= Hand.MaxPoints) => $"{points.Lower}+ PC",
        _ when points.IsExact => $"{points.Lower} PC",
        _ => $"{points.Lower}-{points.Upper} PC"
    };


    /// <summary>"4441" lists spades first. When every order of the four numbers is there, it stops mattering.</summary>
    private static string Layouts(List<string> layouts) {
        var pattern = string.Concat(layouts[0].OrderDescending());
        var orders = 24 / pattern.GroupBy(digit => digit).Select(same => Enumerable.Range(1, same.Count()).Aggregate(1, (product, next) => product * next)).Aggregate((a, b) => a * b);

        return layouts.Count > 1 && layouts.Count == orders && layouts.All(layout => string.Concat(layout.OrderDescending()) == pattern)
            ? $"dowolny układ {pattern}"
            : $"układ {Either(layouts)}";
    }


    private static string Balanced(Hand hand, int? unnamed) {
        return Join(", ", "zrówn.", hand.LongestMajor <= 3 ? "bez starszej czwórki" : "", string.Join(", ", hand.Long.Select(suit => Count(hand.Promised(suit), suit, unnamed))));
    }


    private static IEnumerable<string> Promises(List<Hand> hands, int? unnamed) {
        if (TwoSuiter(hands) is string twoSuiter) {
            yield return twoSuiter;
            yield break;
        }

        var threeSuiters = hands.Where(hand => hand.Long.Count == 3 && hand.Short.Count == 1).ToList();
        var shortages = threeSuiters.Select(hand => hand.Short[0]).Distinct().Order().ToList();
        if (shortages.Count > 1) {
            yield return shortages.Count == 4 ? "dowolna trójkolorowa" : $"trójkolorowa, krótkość w {Either(shortages.Select(suit => Suits[suit].In).ToList())}";
            hands = hands.Except(threeSuiters).ToList();
        }

        while (hands.Count > 0) {
            var hand = hands[0];

            // The suit that changes while everything else stays: "5+ kierów i 5+ trefli" or "5+ kierów i 5+ karo" is a heart suit and any minor.
            var (family, changing) = hand.Long
                .Select(suit => (Family: hands.Where(other => other.Without(hand.Promised(suit)).Contains(hand.Rest(suit))).ToList(), Suit: suit))
                .Append((Family: new List<Hand> { hand }, Suit: -1))
                .MaxBy(choice => choice.Family.Count);
            hands = hands.Except(family).ToList();

            if (family.Count == 1) {
                yield return Join(", ", Fixed(hand, hand.Long, unnamed), Shortness(hand));
                continue;
            }

            var kept = hand.Long.Where(suit => suit != changing).ToList();
            var alternatives = family.Select(other => other.Long.Single(suit => !kept.Contains(suit))).Order().ToList();
            yield return Join(", ", Join(" i ", Fixed(hand, kept, unnamed), Any(hand.Promised(changing), alternatives, kept.Count)), Shortness(hand));
        }
    }


    /// <summary>Two-suiters whose suits are not tied to each other: all of them, all with a major, or both majors either way round.</summary>
    private static string? TwoSuiter(List<Hand> hands) {
        if (hands.Any(hand => hand.Long.Count != 2 || hand.Short.Count > 0)) {
            return null;
        }

        var lengths = hands.SelectMany(hand => hand.Long.Select(hand.Promised)).Distinct().OrderByDescending(length => length.Lower).ToList();
        var pairs = hands.Select(hand => (hand.Long.Min(), hand.Long.Max())).ToHashSet();

        if (lengths.Count == 1 && pairs.Count >= 5) {
            var words = Pair(lengths[0], lengths[0]);
            return pairs.Count == 6 ? $"dowolne {words}" : pairs.Contains((Clubs, Diamonds)) ? null : $"{words}, w tym starszy";
        }

        return lengths.Count == 2 && hands.Count == 2 && pairs.Count == 1 && Group([pairs.Single().Item1, pairs.Single().Item2]) is string group && lengths.All(length => length.IsExact || !length.IsLimited)
            ? $"{Pair(lengths[0], lengths[1])} {group}"
            : null;
    }


    private static string Fixed(Hand hand, List<int> suits, int? unnamed) {
        if (suits.Count == 0) {
            return hand is not { Long.Count: 0, Short.Count: 0, LongestMajor: <= 4 } ? "" : hand.LongestMajor == 4 ? "bez starszej piątki" : "bez starszej czwórki";
        }

        if (suits.Count == 3 && hand.Short.Count == 1) {
            return "trójkolorowa";
        }

        if (suits.Count == 2 && hand.Promised(suits[0]) == hand.Promised(suits[1]) && Group(suits) is string group) {
            var length = hand.Promised(suits[0]);
            if (!length.IsLimited) {
                return $"{length.Lower}-{length.Lower} {group}";
            }

            if (length.Upper - length.Lower <= 1) {
                return $"układ {length.Lower}-{length.Upper} {group}";
            }
        }

        // Without a name the suit of the bid has to come first, or nobody would know which one it is.
        var words = suits.OrderByDescending(suit => suit == unnamed).Select(suit => Count(hand.Promised(suit), suit, unnamed)).ToList();
        return words.Count == 1 ? words[0] : $"{string.Join(", ", words.SkipLast(1))} i {words[^1]}";
    }


    private static string Any(Range length, List<int> suits, int kept) {
        if (suits.Count == 4) {
            return $"{Number(length)} kart w dowolnym kolorze";
        }

        return kept switch {
            0 => $"{Number(length)} {Or(length, suits)}",
            _ when suits.SequenceEqual(Minors) => $"{Number(length)} w młodszym",
            _ when suits.SequenceEqual(Majors) => $"{Number(length)} w starszym",
            1 when suits.Count == 3 => $"{Number(length)} w innym kolorze",
            _ => $"{Number(length)} {Or(length, suits)}"
        };
    }


    private static string Or(Range length, List<int> suits) => Either(suits.Select(suit => Noun(length, suit)).ToList());


    private static string Either(List<string> words) => words.Count == 1 ? words[0] : $"{string.Join(", ", words.SkipLast(1))} lub {words[^1]}";


    private static string Shortness(Hand hand) {
        return string.Join(", ", hand.Short.Select(suit => {
            var length = hand.Tight[suit];
            return $"{(length.Upper == 0 ? "renons" : length.Lower == 1 ? "singel" : "krótkość")} w {Suits[suit].In}";
        }));
    }


    private static string? Group(List<int> suits) {
        return suits.All(Majors.Contains) ? "na starszych" : suits.All(Minors.Contains) ? "na młodszych" : null;
    }


    private static string Pair(Range first, Range second) => $"{(first.IsLimited ? "układ " : "")}{first.Lower}-{second.Lower}";


    private static string Count(Range length, int suit, int? unnamed) {
        var noun = suit != unnamed ? Noun(length, suit) : length is { IsExact: true, Lower: < 5 } ? "karty" : "kart";
        return $"{Number(length)} {noun}";
    }


    private static string Number(Range length) => !length.IsLimited ? $"{length.Lower}+" : length.IsExact ? $"{length.Lower}" : $"{length.Lower}-{length.Upper}";


    private static string Noun(Range length, int suit) => length switch {
        { IsExact: true, Lower: 1 } => Suits[suit].One,
        { IsExact: true, Lower: < 5 } => Suits[suit].Few,
        _ => Suits[suit].Many
    };


    private static string Join(string separator, params string[] parts) => string.Join(separator, parts.Where(part => part != ""));


    private enum Kind {
        Exact,
        Balanced,
        Promises
    }


    private readonly record struct Range(int Lower, int Upper) {

        public bool IsExact => Lower == Upper;

        /// <summary>Of cards: nobody means it when he says that a suit is not longer than ten.</summary>
        public bool IsLimited => Upper < 10;

        public bool IsWithin(Range other) => Lower >= other.Lower && Upper <= other.Upper;

        public bool Touches(Range other) => Lower <= other.Upper + 1 && other.Lower <= Upper + 1;

        public Range With(Range other) => new(Math.Min(Lower, other.Lower), Math.Max(Upper, other.Upper));
    }


    /// <summary>One variant of a bid as ranges of clubs, diamonds, hearts and spades.</summary>
    private sealed class Hand {

        public const int MaxPoints = 37;

        private const int Cards = 13;

        private readonly Range[] _written;


        public Hand(BidNode bid, int? own) {
            Points = Read(bid.PointsRange, MaxPoints);
            _written = [Read(bid.ClubsCardRange, Cards), Read(bid.DiamondsCardRange, Cards), Read(bid.HeartsCardRange, Cards), Read(bid.SpadesCardRange, Cards)];
            Tight = Tightened(_written);

            Long = Suits.Select((_, suit) => suit)
                .Where(suit => Tight[suit].Lower >= 4)
                .OrderByDescending(suit => Tight[suit].Lower)
                .ThenByDescending(suit => suit == own)
                .ThenByDescending(suit => suit)
                .ToList();

            // No more than one suit may be named without breaking the balance of the hand.
            var balanced = Long.Count < 2 && Tight.All(suit => suit is { Lower: >= 1, Upper: <= 5 });
            Kind = Tight.All(suit => suit.IsExact) ? Kind.Exact : balanced ? Kind.Balanced : Kind.Promises;

            if (Kind == Kind.Promises && Long.Count == 0 && own is int suit && Tight[suit].Lower >= 2) {
                Long = [suit];
            }
        }


        public Range Points { get; }

        /// <summary>What the four ranges leave of each other, given that a hand has thirteen cards.</summary>
        public Range[] Tight { get; }

        public Kind Kind { get; }

        /// <summary>The suits the hand promises, the longest first.</summary>
        public List<int> Long { get; }

        public List<int> Short => Suits.Select((_, suit) => suit).Where(suit => _written[suit].Upper <= 1).Reverse().ToList();

        public int LongestMajor => Majors.Max(suit => _written[suit].Upper);

        public string Layout => string.Concat(Tight.Reverse().Select(suit => suit.Lower));


        public Range Promised(int suit) => Tight[suit].IsExact ? Tight[suit] : new(Tight[suit].Lower, _written[suit].Upper);


        /// <summary>Everything promised besides one suit, in a form that can be compared.</summary>
        public string Rest(int except) {
            return string.Join(' ', Long.Where(suit => suit != except).Order().Select(suit => $"{suit}:{Promised(suit)}")) + "|" + string.Join(' ', Short);
        }


        /// <summary>What remains of the hand without any one of its suits of this length.</summary>
        public IEnumerable<string> Without(Range length) => Long.Where(suit => Promised(suit) == length).Select(Rest);


        public bool IsWithin(Hand other) {
            return Points.IsWithin(other.Points) && Tight.Zip(other._written).All(suit => suit.First.IsWithin(suit.Second));
        }


        private static Range Read(NumberRange? range, int limit) => new(range?.Lower ?? 0, Math.Min(range?.Upper ?? limit, limit));


        private static Range[] Tightened(Range[] suits) {
            var lower = Cards - suits.Sum(suit => suit.Upper);
            var upper = Cards - suits.Sum(suit => suit.Lower);
            var tight = suits.Select(suit => new Range(Math.Max(suit.Lower, lower + suit.Upper), Math.Min(suit.Upper, upper + suit.Lower))).ToArray();

            // Ranges no hand can meet are shown the way they were written.
            return tight.All(suit => suit.Lower <= suit.Upper) ? tight : suits;
        }
    }
}
