using Model.Bidding.AI;
using Model.Bidding.Bids;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Engine;

/// <summary>Calls the engine finds in the tree. Every scenario has its own small system.</summary>
public class SystemBiddingTests {

    private const string Balanced13 = "KQ5.A742.K83.J64";
    private const string Spades13 = "AK742.83.K94.Q64";


    [Fact]
    public void Opens_with_the_cheapest_matching_bid() {
        Assert.Equal("1H", Open(Node("1NT", "12-14"), Node("1H", "12+", h: "4+"), Node("1C", "20+")));
    }


    [Fact]
    public void Lower_priority_number_beats_a_cheaper_bid() {
        Assert.Equal("1NT", Open(Node("1NT", "12-14"), Node("1H", "12+", with: node => node.Priority = 1)));
    }


    [Fact]
    public void Preferred_bid_beats_a_cheaper_one() {
        Assert.Equal("1NT", Open(Node("1NT", with: node => node.IsPreferred = true), Node("1H")));
    }


    [Fact]
    public void Priority_counts_before_preference() {
        Assert.Equal("1H", Open(Node("1NT", with: node => (node.IsPreferred, node.Priority) = (true, 1)), Node("1H")));
    }


    [Fact]
    public void Disabled_bid_is_skipped() {
        Assert.Equal("1NT", Open(Node("1NT"), Node("1H", with: node => node.IsDisabled = true)));
    }


    [Fact]
    public void Passes_when_nothing_matches() {
        var answer = EngineProbe.Ask(Build([Node("1NT", "15-17")]), Balanced13, "");

        Assert.Equal("p", answer.Call);
        Assert.False(answer.Bid.IsFromSystem);
    }


    [Fact]
    public void System_bid_is_explained_by_its_condition() {
        var answer = EngineProbe.Ask(Build([Node("1NT", "12-14")]), Balanced13, "");

        Assert.True(answer.Bid.IsFromSystem);
        Assert.Equal("1NT 12-14", answer.Bid.Explanation);
    }


    [Fact]
    public void Opens_in_fourth_seat() {
        Assert.Equal("1NT", EngineProbe.Ask(Build([Node("1NT", "12-14")]), Balanced13, "p p p").Call);
    }


    [Fact]
    public void Legal_opening_is_preferred_to_a_defence() {
        var system = Build([Node("1S", "12+", s: "5+")], Node("X", "12+", after: "1H"));
        Assert.Equal("1S", EngineProbe.Ask(system, Spades13, "1H").Call);
    }


    [Theory]
    [InlineData("1H", "X")]
    [InlineData("1S", "X")]
    [InlineData("1D", "p")]
    public void Defence_answers_only_the_bids_it_lists(string opening, string expected) {
        Assert.Equal(expected, EngineProbe.Ask(Build([], Node("X", "12+", after: "1H 1S"), Node("2C")), Balanced13, opening).Call);
    }


    [Fact]
    public void Response_is_a_matching_child_of_partners_bid() {
        var system = Build([Node("1H", "12-17", h: "5+", next: [Node("2H", "6-9", h: "3+"), Node("1S", "6+", s: "4+"), Node("3H", "10-12", h: "4+")])]);

        Assert.Equal("1S", EngineProbe.Ask(system, "KJ74.Q83.J942.64", "1H p").Call);
        Assert.Equal("2H", EngineProbe.Ask(system, "K74.Q83.J9432.64", "1H p").Call);
        Assert.Equal("3H", EngineProbe.Ask(system, "K74.KQ83.Q943.64", "1H p").Call);
    }


    [Fact]
    public void Convention_beats_a_cheaper_response() {
        var system = Build([Node("1H", next: [Node("1S"), Node("2NT", with: node => node.Convention = "Jacoby")])]);
        Assert.Equal("2NT", EngineProbe.Ask(system, Balanced13, "1H p").Call);
    }


    [Fact]
    public void Opener_rebids_under_the_response() {
        var system = Build([Node("1H", "12-17", next: [Node("2H", "6-9", next: [Node("3H", "15"), Node("4H", "16-17")])])]);
        Assert.Equal("4H", EngineProbe.Ask(system, "K83.AQJ52.KQ3.64", "1H p 2H p").Call);
    }


    [Fact]
    public void Interjection_switches_to_the_variant_written_for_it() {
        var plain = Node("2H", "6-9");
        var afterDouble = Node("2H", "0-9", after: "X");
        var system = Build([Node("1H", next: [plain, afterDouble])]);

        Assert.Same(plain, EngineProbe.Ask(system, "K74.Q83.J9432.64", "1H p").Bid);
        Assert.Same(afterDouble, EngineProbe.Ask(system, "K74.Q83.J9432.64", "1H X").Bid);
        Assert.Same(plain, EngineProbe.Ask(system, "K74.Q83.J9432.64", "1H 1S").Bid);
        Assert.Equal("p", EngineProbe.Ask(system, "974.Q83.J9432.64", "1H p").Call);
    }


    [Fact]
    public void Partner_reads_the_variant_that_was_bid() {
        var system = Build([Node("1H", next: [Node("2H", next: Node("4H")), Node("2H", after: "X", next: Node("3H"))])]);

        Assert.Equal("4H", EngineProbe.Ask(system, Balanced13, "1H p 2H p").Call);
        Assert.Equal("3H", EngineProbe.Ask(system, Balanced13, "1H X 2H p").Call);
    }


    [Fact]
    public void Continuation_adds_the_children_of_the_other_node() {
        var target = Node("1S", next: Node("2S", s: "4+"));
        var source = Node("1S", next: Node("2C", c: "6+"), with: node => node.ContinuationNodeId = target.NodeId);
        var system = Build([Node("1C", next: Node("1H", next: source)), Node("1D", next: Node("1H", next: target))]);

        Assert.Equal("2S", EngineProbe.Ask(system, "KJ74.KQ83.J942.6", "1C p 1H p 1S p").Call);
    }


    [Fact]
    public void Branch_under_a_disabled_bid_is_unreachable() {
        var system = Build([Node("1H", "12+", next: [Node("2H", with: node => node.IsDisabled = true, next: Node("4H"))])]);

        Assert.False(EngineProbe.Ask(system, "974.Q83.J9432.64", "1H p").Bid.IsFromSystem);
        Assert.False(EngineProbe.Ask(system, Balanced13, "1H p 2H p").Bid.IsFromSystem);
    }


    [Fact]
    public void Two_meanings_of_partners_bid_agree_on_the_answer() {
        var system = Build([Node("1C", "12-14", next: Node("1D", "0-7")), Node("1C", "18+", next: Node("1D", "0-7"))]);
        var answer = EngineProbe.Ask(system, "974.Q83.J9432.64", "1C p");

        Assert.Equal("1D", answer.Call);
        Assert.Equal(2, answer.Engine.Branches.Count);
    }


    [Fact]
    public void Two_meanings_with_different_answers_are_an_error() {
        var system = Build([Node("1C", "12-14", next: Node("1D")), Node("1C", "18+", next: Node("1H"))]);

        var exception = Assert.Throws<Exception>(() => EngineProbe.Ask(system, Balanced13, "1C p"));
        Assert.StartsWith("Multiple tree branches possible", exception.Message);
    }


    [Fact]
    public void System_answer_in_one_meaning_and_natural_in_the_other_is_an_error() {
        var system = Build([Node("1C", "12-14", next: Node("2NT")), Node("1C", "18+")]);

        var exception = Assert.Throws<Exception>(() => EngineProbe.Ask(system, Balanced13, "1C p"));
        Assert.StartsWith("Some branches are system, some are natural", exception.Message);
    }


    private static string Open(params BidNode[] openings) {
        return EngineProbe.Ask(Build(openings), Balanced13, "").Call;
    }
}
