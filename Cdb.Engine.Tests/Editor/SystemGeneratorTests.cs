using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Bidding.Generator;
using Model.Enums;
using static Cdb.EngineTests.Notation;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Editor;

/// <summary>
/// Trees are compared as text, one line per bid: <c>(interjections) call p:priority</c>, responses indented.
/// </summary>
public class SystemGeneratorTests {

    [Fact]
    public void Rules_of_the_seed_give_the_recorded_tree() {
        var system = SystemGenerator.Generate("Naturalny", Seed("Naturalny").Generator!);

        Snapshot.Matches("Naturalny generated", [.. system.AllNodes().Select(node =>
            $"{string.Join(" > ", node.GetPath().Select(Label))} | {node.NodeId} | p:{node.Priority} | {Ranges(node)} | {Flags(node)} | {node.Condition}")]);
    }


    [Fact]
    public void Identity_of_a_bid_follows_from_its_rule_and_place() {
        var opening = Opening(4, Suit(SuitSet.Clubs));
        var response = Rule(5, RuleSection.Response, Suit(SuitSet.Diamonds));
        var nodes = Generate(opening, response).AllNodes().ToArray();

        // The first one is also the 1♣ opening of the seed Naturalny.
        Assert.Equal("347877f0-e5ac-3836-50d1-23d4b9510d33", nodes[0].NodeId.ToString());
        Assert.Equal(nodes.Select(node => node.NodeId), Generate(opening, response).AllNodes().Select(node => node.NodeId));
        Assert.Equal(2, nodes.Select(node => node.NodeId).Distinct().Count());
    }


    [Fact]
    public void Suit_pattern_opens_every_suit_of_the_set_at_the_lowest_level() {
        Assert.Equal(["1C", "1D", "1H", "1S"], Openings(Opening(1, Suit(SuitSet.Any))));
        Assert.Equal(["1H", "1S"], Openings(Opening(1, Suit(SuitSet.Majors))));
        Assert.Equal(["1C", "1D"], Openings(Opening(1, Suit(SuitSet.Minors))));
        Assert.Equal(["1D"], Openings(Opening(1, Suit(SuitSet.Diamonds))));
    }


    [Fact]
    public void Level_above_the_lowest_needs_a_jump() {
        Assert.Empty(Openings(Opening(1, Suit(SuitSet.Majors, level: 2))));
        Assert.Equal(["2H", "2S"], Openings(Opening(1, Suit(SuitSet.Majors, jump: true))));
        Assert.Equal(["3H", "3S"], Openings(Opening(1, Suit(SuitSet.Majors, level: 3, jump: true))));
        Assert.Empty(Openings(Opening(1, Suit(SuitSet.Majors, level: 1, jump: true))));
    }


    [Fact]
    public void No_trump_takes_any_legal_level() {
        Assert.Equal(["1NT"], Openings(Opening(1, new RuleBid { Kind = RuleBidKind.NoTrump })));
        Assert.Equal(["3NT"], Openings(Opening(1, new RuleBid { Kind = RuleBidKind.NoTrump, Level = 3 })));
    }


    [Fact]
    public void Raise_double_and_redouble_have_nothing_to_open_with() {
        Assert.Empty(Openings(Opening(1, new RuleBid { Kind = RuleBidKind.Raise }), Opening(2, new RuleBid { Kind = RuleBidKind.Double }), Opening(3, new RuleBid { Kind = RuleBidKind.Redouble })));
    }


    [Fact]
    public void Responses_stay_out_of_partners_suit_and_raise_it_to_game() {
        Check("""
            1H p:0
              1S p:0
              2C p:0
              2D p:0
              4H p:0
            """, Opening(1, Suit(SuitSet.Hearts)), Rule(2, RuleSection.Response, Suit(SuitSet.Any)), Rule(3, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise }));

        Check("""
            1D p:0
              2D p:0
              5D p:0
            """, Opening(1, Suit(SuitSet.Diamonds)), Rule(2, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise }), Rule(3, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise, Level = 2 }));
    }


    [Fact]
    public void Response_can_be_limited_to_one_kind_of_opening() {
        Check("""
            1H p:0
              2H p:0
            1S p:0
            1NT p:0
              2C p:0
            """,
            Opening(1, Suit(SuitSet.Majors)), Opening(2, new RuleBid { Kind = RuleBidKind.NoTrump }),
            Rule(3, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise, Level = 2 }, rule => rule.After = Suit(SuitSet.Hearts, level: 1)),
            Rule(4, RuleSection.Response, Suit(SuitSet.Clubs), rule => rule.After = new RuleBid { Kind = RuleBidKind.NoTrump, Level = 1 }));
    }


    [Fact]
    public void Defence_answers_the_openings_it_names_and_alike_ones_are_merged() {
        // The overcalls differ by what they promise in the opponents' suit, so only the double after both majors is one bid.
        Check("""
            (1H/1S) X p:0
            (1C) 1S p:10
            (1D) 1S p:10
            """,
            Rule(1, RuleSection.Defence, new RuleBid { Kind = RuleBidKind.Double }, rule => rule.After = Suit(SuitSet.Majors, level: 1)),
            Rule(2, RuleSection.Defence, Suit(SuitSet.Spades), rule => (rule.After, rule.OpponentSuitRange, rule.Priority) = (Suit(SuitSet.Minors, level: 1), new NumberRange(0, 3), 1)));
    }


    [Fact]
    public void Response_to_a_defence_is_not_a_response_to_an_opening() {
        Check("""
            1S p:0
            (1C/1D/1H) 1S p:0
              2S p:0
            """,
            Opening(1, Suit(SuitSet.Spades)),
            Rule(2, RuleSection.Defence, Suit(SuitSet.Spades), rule => rule.After = Suit(SuitSet.Any, level: 1)),
            Rule(3, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise, Level = 2 }, rule => rule.AfterDefence = true));
    }


    /// <summary>The rule for 2♣ names no interjection, so it holds after any that leaves 2♣ as the lowest bid in the suit.</summary>
    [Fact]
    public void Response_after_an_interjection_comes_before_the_plain_one_and_climbs_over_it() {
        Check("""
            1H p:0
              (X) XX p:0
              (1S/1NT/X) 2C p:0
              1NT p:0
            """,
            Opening(1, Suit(SuitSet.Hearts)),
            Rule(2, RuleSection.InterjectedResponse, Suit(SuitSet.Clubs, level: 2), rule => rule.Interjection = null),
            Rule(3, RuleSection.InterjectedResponse, new RuleBid { Kind = RuleBidKind.Redouble }, rule => rule.Interjection = new RuleBid { Kind = RuleBidKind.Double }),
            Rule(4, RuleSection.Response, new RuleBid { Kind = RuleBidKind.NoTrump }));
    }


    [Fact]
    public void Ranges_go_to_the_suits_they_are_about() {
        var system = Generate(
            Rule(1, RuleSection.Defence, Suit(SuitSet.Spades), rule => {
                rule.After = Suit(SuitSet.Hearts, level: 1);
                rule.BidSuitRange = new NumberRange(5, null);
                rule.OpponentSuitRange = new NumberRange(null, 2);
                rule.OtherSuitsRange = new NumberRange(1, 4);
                rule.OpponentStops = 1;
            }),
            Rule(2, RuleSection.Response, Suit(SuitSet.Diamonds), rule => {
                rule.AfterDefence = true;
                rule.PartnerSuitRange = new NumberRange(0, 2);
                rule.OtherSuitsRange = new NumberRange();
            }));

        var overcall = Assert.Single(system.Defences()!.Bids);
        Assert.Equal("S 5+ H <2 D 1-4 C 1-4 stops H 1", Ranges(overcall));
        Assert.Equal("S 0-2", Ranges(Assert.Single(overcall.NextBids)));
    }


    [Fact]
    public void Empty_range_for_the_bid_suit_still_keeps_the_general_one_away_from_it() {
        var node = Generate(Opening(1, Suit(SuitSet.Spades), rule => (rule.BidSuitRange, rule.OtherSuitsRange) = (new NumberRange(), new NumberRange(0, 4)))).Openings().Bids[0];
        Assert.Equal("H 0-4 D 0-4 C 0-4", Ranges(node));
    }


    [Fact]
    public void Rule_flags_and_roles_are_carried_over() {
        var system = Generate(
            Opening(1, Suit(SuitSet.Spades), rule => (rule.OneRoundForcing, rule.SettlesColor) = (true, true)),
            Rule(2, RuleSection.InterjectedResponse, new RuleBid { Kind = RuleBidKind.Double }, rule => (rule.Interjection, rule.GameForcing, rule.SignOff, rule.SettlesColor) = (Suit(SuitSet.Clubs, level: 2), true, true, true)));

        var opening = system.Openings().Bids[0];
        Assert.Equal("opener forcing settles:Spades", Flags(opening));
        Assert.Equal("game-forcing sign-off", Flags(opening.NextBids[0]));
    }


    [Fact]
    public void Lower_priority_number_wins_and_higher_suits_can_come_first() {
        Check("""
            1H p:21
            1S p:20
            """, Opening(1, Suit(SuitSet.Majors), rule => (rule.Priority, rule.HigherFirst) = (2, true)));
    }


    [Theory]
    [InlineData("", "")]
    [InlineData("pts 12-14", "12-14 PC.")]
    [InlineData("pts 15+, bid 5+", "15+ PC, 5+ pików.")]
    [InlineData("pts 15-15, bid 6-6, other -3", "Dokładnie 15 PC, dokładnie 6 pików, 0-3 kierów, 0-3 kar, 0-3 trefli.")]
    [InlineData("bid -4, other 0-4", "Brak piątki.")]
    [InlineData("bid 1-4, other 0-4", "1-4 pików, 0-4 kierów, 0-4 kar, 0-4 trefli.")]
    [InlineData("forcing", "Forsujące.")]
    [InlineData("forcing, game, off", "Forsujące do końcówki, do gry.")]
    [InlineData("pts 12+, text", "długi kolor {kolor}")]
    public void Condition_is_put_together_from_the_rule(string conditions, string expected) {
        var rule = Opening(1, Suit(SuitSet.Spades), rule => {
            foreach (var condition in conditions.Split(", ", StringSplitOptions.RemoveEmptyEntries).Select(part => part.Split(' '))) {
                switch (condition[0]) {
                    case "pts": rule.PointsRange = Notation.Range(condition[1]); break;
                    case "bid": rule.BidSuitRange = Notation.Range(condition[1]); break;
                    case "other": rule.OtherSuitsRange = Notation.Range(condition[1]); break;
                    case "forcing": rule.OneRoundForcing = true; break;
                    case "game": rule.GameForcing = true; break;
                    case "off": rule.SignOff = true; break;
                    case "text": rule.Condition = "długi kolor {kolor}"; break;
                }
            }
        });

        Assert.Equal(expected.Replace("{kolor}", "pików"), Generate(rule).Openings().Bids[0].Condition);
    }


    [Theory]
    [InlineData(SuitSet.Clubs, 0, "Bez zatrzymania w treflach.")]
    [InlineData(SuitSet.Diamonds, 1, "Zatrzymanie w karach.")]
    [InlineData(SuitSet.Hearts, 1, "Zatrzymanie w kierach.")]
    [InlineData(SuitSet.Spades, 2, "Zatrzymanie w pikach.")]
    public void Condition_names_the_stop_in_the_opponents_suit(SuitSet opponents, int stops, string expected) {
        var rule = Rule(1, RuleSection.Defence, new RuleBid { Kind = RuleBidKind.NoTrump }, rule => (rule.After, rule.OpponentStops) = (Suit(opponents, level: 1), stops));
        Assert.Equal(expected, Assert.Single(Generate(rule).Defences()!.Bids).Condition);
    }


    [Fact]
    public void Suit_name_in_the_text_is_empty_for_a_bid_without_a_suit() {
        Assert.Equal("Kolor:  .", Generate(Opening(1, new RuleBid { Kind = RuleBidKind.NoTrump }, rule => rule.Condition = "Kolor: {kolor} .")).Openings().Bids[0].Condition);
    }


    internal static SystemRule Rule(int id, RuleSection section, RuleBid bid, Action<SystemRule>? with = null) {
        var rule = new SystemRule { RuleId = new Guid($"00000000-0000-0000-0000-{id:D12}"), Section = section, Bid = bid };
        with?.Invoke(rule);
        return rule;
    }


    internal static SystemRule Opening(int id, RuleBid bid, Action<SystemRule>? with = null) => Rule(id, RuleSection.Opening, bid, with);

    internal static RuleBid Suit(SuitSet suits, int? level = null, bool jump = false) => new() { Kind = RuleBidKind.Suit, Suits = suits, Level = level, Jump = jump };

    internal static BiddingSystem Generate(params SystemRule[] rules) => SystemGenerator.Generate("Test", [.. rules]);


    private static string Tree(BiddingSystem system) {
        return string.Join('\n', system.AllNodes().Select(node => new string(' ', 2 * node.GetDepth()) + $"{Label(node)} p:{node.Priority}"));
    }


    private static string Label(BidNode node) => (node.HasInterjections ? $"({string.Join('/', node.Interjections.Select(Write))}) " : "") + Write(node);

    private static void Check(string expected, params SystemRule[] rules) => Assert.Equal(expected.ReplaceLineEndings("\n"), Tree(Generate(rules)));

    private static string[] Openings(params SystemRule[] rules) => [.. Generate(rules).Openings().Bids.Select(Write)];


    private static string Ranges(BidNode node) {
        var parts = new (string Name, object? Value)[] {
            ("PC", node.PointsRange), ("S", node.SpadesCardRange), ("H", node.HeartsCardRange), ("D", node.DiamondsCardRange), ("C", node.ClubsCardRange),
            ("stops S", node.SpadesStops), ("stops H", node.HeartsStops), ("stops D", node.DiamondsStops), ("stops C", node.ClubsStops)
        };

        return string.Join(' ', parts.Where(part => part.Value != null).Select(part => FormattableString.Invariant($"{part.Name} {part.Value}")));
    }


    private static string Flags(BidNode node) {
        var flags = new (bool Set, string Name)[] {
            (node.OpenerBid, "opener"), (node.OneRoundForcing, "forcing"), (node.GameForcing, "game-forcing"), (node.SignOff, "sign-off"),
            (node.OutputGameColor != null, $"settles:{node.OutputGameColor}")
        };

        return string.Join(' ', flags.Where(flag => flag.Set).Select(flag => flag.Name));
    }
}
