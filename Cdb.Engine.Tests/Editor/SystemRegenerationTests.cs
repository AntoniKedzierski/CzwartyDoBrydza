using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Bidding.Generator;
using static Cdb.EngineTests.Editor.SystemGeneratorTests;
using static Cdb.EngineTests.Notation;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Editor;

/// <summary>
/// Generating again over a tree the author has changed by hand. The starting tree is 1♥ and 1♠, each with a raise to the two level.
/// </summary>
public class SystemRegenerationTests {

    private readonly BiddingSystem _current;

    private BidNode Hearts => _current.Openings().Bids[0];

    private BidNode Spades => _current.Openings().Bids[1];


    public SystemRegenerationTests() {
        _current = Generate(Majors(), Raise());
    }


    [Fact]
    public void Same_rules_leave_the_seed_with_its_hand_made_changes() {
        var result = SystemGenerator.Regenerate(Seed("Naturalny"), Seed("Naturalny").Generator!, out var conflicts);

        Assert.Equal(WithWholeStops(SeedJson("Naturalny")), WithWholeStops(BiddingSystemJson.DumpSystem(result, indented: true)));
        Assert.Empty(conflicts);
    }


    [Fact]
    public void Untouched_tree_takes_the_new_rules() {
        var (tree, conflicts) = Regenerate(Majors(points: 13), Raise(points: 7));

        Assert.Equal("1H 13+ > 2H 7+ ; 1S 13+ > 2S 7+", tree);
        Assert.Equal("", conflicts);
    }


    [Fact]
    public void Change_made_by_hand_survives_rules_that_leave_the_bid_alone() {
        Hearts.PointsRange = new NumberRange(11, null);
        Spades.NextBids[0].PointsRange = new NumberRange(5, null);

        Assert.Equal(("1H 11+ > 2H 6+ ; 1S 12+ > 2S 5+", ""), Regenerate(Majors(), Raise()));
    }


    [Fact]
    public void Changed_bid_keeps_its_place_and_gets_the_new_responses() {
        Hearts.PointsRange = new NumberRange(11, null);
        Assert.Equal(("1H 11+ > 2H 7+ ; 1S 12+ > 2S 7+", ""), Regenerate(Majors(), Raise(points: 7)));
    }


    [Fact]
    public void Rules_win_over_a_change_to_the_same_bid_and_report_it() {
        Hearts.PointsRange = new NumberRange(11, null);
        Spades.NextBids[0].PointsRange = new NumberRange(5, null);

        Assert.Equal(("1H 13+ > 2H 7+ ; 1S 13+ > 2S 7+", "1H ; 1S 2S"), Regenerate(Majors(points: 13), Raise(points: 7)));
    }


    [Fact]
    public void Deleted_bid_stays_deleted_until_the_rules_change_it() {
        Hearts.NextBids.Clear();

        Assert.Equal(("1H 12+ ; 1S 12+ > 2S 6+", ""), Regenerate(Majors(), Raise()));
        Assert.Equal(("1H 12+ > 2H 7+ ; 1S 12+ > 2S 7+", "1H 2H"), Regenerate(Majors(), Raise(points: 7)));
    }


    [Fact]
    public void Bid_whose_rule_is_gone_goes_too_and_is_reported_only_when_it_was_changed() {
        Hearts.NextBids[0].Description = "mine";
        Assert.Equal(("1H 12+ ; 1S 12+", "1H 2H"), Regenerate(Majors()));
    }


    [Fact]
    public void Added_bids_stay_behind_the_generated_ones_with_everything_under_them() {
        Hearts.NextBids.Insert(0, Node("1NT", "8+", next: Node("3NT", "18+")));
        _current.Openings().Bids.Insert(0, Node("1C", "16+"));

        Assert.Equal(("1H 13+ > 2H 7+ > 1NT 8+ >> 3NT 18+ ; 1S 13+ > 2S 7+ ; 1C 16+", ""), Regenerate(Majors(points: 13), Raise(points: 7)));
    }


    [Fact]
    public void Added_bid_that_loses_its_parent_is_reported_and_dropped() {
        Hearts.NextBids[0].NextBids.Add(Node("4H", "15+"));
        Assert.Equal(("1H 12+ ; 1S 12+", "1H 2H 4H"), Regenerate(Majors()));
    }


    [Fact]
    public void Path_of_a_conflict_shows_the_interjections() {
        var rules = new[] { Majors(), Rule(3, RuleSection.InterjectedResponse, new RuleBid { Kind = RuleBidKind.Raise, Level = 3 }, rule => rule.Interjection = Suit(SuitSet.Spades)) };
        var current = Generate(rules);
        current.Openings().Bids[0].NextBids[0].Description = "mine";

        SystemGenerator.Regenerate(current, [rules[0]], out var conflicts);
        Assert.Equal(["1♡ (1♠/2♠) 3♡"], conflicts.Select(conflict => conflict.Path));
    }


    [Fact]
    public void Marks_of_the_engine_are_no_change() {
        Hearts.IsFromSystem = true;
        Hearts.Explanation = "said";
        Hearts.AiSource = "somewhere";

        Assert.Equal(("1H 13+ > 2H 6+ ; 1S 13+ > 2S 6+", ""), Regenerate(Majors(points: 13), Raise()));
    }


    [Fact]
    public void Other_roots_are_passed_on_and_the_new_rules_are_stored() {
        _current.Roots.Add(new Root { Name = "Konwencje", Bids = [Node("4NT")] });
        var rules = new List<SystemRule> { Majors() };

        var result = SystemGenerator.Regenerate(_current, rules, out _);
        Assert.Equal(["Otwarcia", "Obrona", "Konwencje"], result.Roots.Select(root => root.Name));
        Assert.Same(rules, result.Generator);
    }


    [Fact]
    public void Tree_written_by_hand_is_kept_beside_the_generated_one() {
        var current = Build([Node("1H", "11+", h: "5+")]);
        var result = SystemGenerator.Regenerate(current, [Majors()], out var conflicts);

        Assert.Equal(["1H 12+", "1S 12+", "1H 11+"], result.Openings().Bids.Select(Say));
        Assert.Empty(conflicts);
    }


    private static SystemRule Majors(int points = 12) => Opening(1, Suit(SuitSet.Majors), rule => rule.PointsRange = new NumberRange(points, null));

    private static SystemRule Raise(int points = 6) => Rule(2, RuleSection.Response, new RuleBid { Kind = RuleBidKind.Raise, Level = 2 }, rule => rule.PointsRange = new NumberRange(points, null));


    /// <summary>The openings after generating again, <c>&gt;</c> before a response and <c>&gt;&gt;</c> before what follows it, and the conflicts.</summary>
    private (string Tree, string Conflicts) Regenerate(params SystemRule[] rules) {
        var result = SystemGenerator.Regenerate(_current, [.. rules], out var conflicts);
        var labels = conflicts.Select(conflict => conflict.Path.Replace('♡', 'H').Replace("♠", "S"));

        return (string.Join(" ; ", result.Openings().Bids.Select(node => Say(node) + string.Concat(node.NextBids.Select(response =>
            $" > {Say(response)}" + string.Concat(response.NextBids.Select(rebid => $" >> {Say(rebid)}")))))), string.Join(" ; ", labels));
    }


    /// <summary>The stored document has 1.0 in places where the rules write 1.</summary>
    private static string WithWholeStops(string json) => json.Replace("Stops\": 1.0", "Stops\": 1");

    private static string Say(BidNode node) => $"{Write(node)} {node.PointsRange}";
}
