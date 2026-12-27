using Model.Bidding;
using Model.Bidding.AI.Engine;
using Model.Bidding.Bids;
using Model.Enums;
using static Cdb.EngineTests.Notation;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Engine;

/// <summary>
/// Behaviour from section 10 of <c>Cdb.Engine/docs/model-reference.md</c> that looks unintended. These tests hold it in place, they do
/// not approve of it: whoever fixes a quirk changes its test in the same commit.
/// </summary>
public class QuirkTests {

    [Fact]
    public void Q01_after_a_double_any_suit_at_the_same_level_is_legal() {
        var auction = Auction("1H X");

        Assert.True(Call("1C").IsBidLegal(auction));
        Assert.False(AuctionRules.IsLegal(auction, Call("1C")));
        auction.Submit(Call("1C"));
    }


    [Theory]
    [InlineData("1H p", "X")]
    [InlineData("1H X p", "XX")]
    [InlineData("", "X")]
    [InlineData("", "XX")]
    public void Q02_partner_can_be_doubled_and_redoubled(string calls, string call) {
        Assert.True(Call(call).IsBidLegal(Auction(calls)));
        Assert.False(AuctionRules.IsLegal(Auction(calls), Call(call)));
    }


    [Fact]
    public void Q03_contract_colour_with_its_proposer_is_the_first_suit_of_the_auction() {
        var auction = Auction("1C p 1H p");

        Assert.Equal(BidColor.Clubs, auction.GetCurrentContractColor(out _));
        Assert.Equal(BidColor.Hearts, auction.GetCurrentContractColor());
    }


    [Fact]
    public void Q03_so_a_minimum_hand_raises_the_settled_suit_instead_of_passing() {
        var raise = Node("2S", "12-14", s: "4+", with: node => node.OutputGameColor = BidColor.Spades);
        var system = Build([Node("1D", "12-17", d: "4+", next: Node("1S", "6-9", s: "4+", next: raise))]);

        Assert.Equal("3S", EngineProbe.Ask(system, "KJ74.Q83.J942.64", "1D p 1S p 2S p").Call);
    }


    [Fact]
    public void Q04_no_trump_invitation_out_of_reach_ends_in_a_pass_and_not_in_a_suit_invitation() {
        var system = Build([Node("1D", "12-17", d: "4+", next: Node("3C", "10-11", s: "3+", h: "2+", d: "2+", c: "4+"))]);
        var answer = EngineProbe.Ask(system, "KQ84.K83.AJ92.64", "1D p 3C p");

        Assert.Equal("p", answer.Call);
        Assert.StartsWith("Nie można zgłosić 3NoTrump", answer.Bid.Explanation);
    }


    [Fact]
    public void Q05_lowest_bid_without_a_limit_can_go_past_the_seven_level() {
        var auction = Auction("7H");

        Assert.Equal(8, BidNode.SubmitLowest(auction, BidColor.Hearts, "").Value);
        Assert.Equal(8, BidNode.SubmitLowestLegalGameOrDouble(auction, BidColor.Hearts, "").Value);
        Assert.False(BidNode.SubmitLowest(auction, BidColor.Hearts, "").IsBidLegal(auction));
    }


    [Fact]
    public void Q06_after_partner_leaves_the_system_own_promises_are_counted_as_his() {
        var system = Build([Node("1S", "12-17", s: "5+", next: Node("2S", "6-9"))]);

        // Twelve points opposite a bid that promises nothing: game comes from adding the opening bid to the hand that made it.
        Assert.Equal("4S", EngineProbe.Ask(system, "AQ752.K83.Q83.64", "1S p 3S p").Call);
    }


    [Fact]
    public void Q07_off_system_branch_remembers_only_the_newest_bid_and_can_return_to_the_tree() {
        var system = Build([Node("1S", "12-17", s: "5+", next: Node("3C", "10+", next: Node("3H", h: "3+")))]);
        const string hand = "AQJ52.K83.K83.64";

        var natural = EngineProbe.Ask(system, hand, "1S p 2D p");
        Assert.Equal("2S", natural.Call);
        Assert.Equal("1♠·(2♠)", Assert.Single(natural.Engine.Branches).ToString());

        var returned = EngineProbe.Ask(system, hand, "1S p 2D p 2S p 3C p");
        Assert.Equal("3H", returned.Call);
        Assert.True(returned.Bid.IsFromSystem);
        Assert.IsNotType<ExtendedSystemBranch>(Assert.Single(returned.Engine.Branches));
    }


    [Fact]
    public void Q08_after_losing_the_thread_partners_next_bid_is_read_as_an_opening() {
        var system = Build([Node("1C", "12+", c: "3+"), Node("2H", "6-10", h: "6+", next: Node("4H", "14+", h: "3+"))]);
        var answer = EngineProbe.Ask(system, "K8.A742.KQ983.J6", "1C p p 1S 2H p");

        Assert.Equal("4H", answer.Call);
        Assert.True(answer.Bid.IsFromSystem);
    }


    [Fact]
    public void Q09_engine_returns_the_node_of_the_shared_tree_and_writes_to_it() {
        var node = Node("1NT", "12-14");
        Assert.False(node.IsFromSystem);

        Assert.Same(node, EngineProbe.Ask(Build([node]), "KQ5.A742.K83.J64", "").Bid);
        Assert.True(node.IsFromSystem);
        Assert.Equal(node.Condition, node.Explanation);
    }


    [Fact]
    public void Q10_no_trump_as_the_settled_colour_throws() {
        var system = Build([Node("1NT", "12-14", next: Node("2NT", "10+", with: node => node.OutputGameColor = BidColor.NoTrump))]);

        var exception = Assert.Throws<Exception>(() => EngineProbe.Ask(system, "KQ5.A742.K83.J64", "1NT p 2NT p"));
        Assert.Equal("Invalid color", exception.Message);
    }


    [Fact]
    public void Q11_colour_distribution_is_not_checked() {
        Assert.True(Node("1C", with: node => node.ColorDistribution = "4-4-4-1").Matches(Hand("KQ5.A742.K83.J64")));
    }


    [Fact]
    public void Q12_after_partners_pass_the_engine_always_passes() {
        var system = Build([Node("1S", "12+", s: "5+", next: Node("2S", "6-9"))]);
        const string strong = "AKQJ52.AK3.AK8.6";

        var answer = EngineProbe.Ask(system, strong, "1S 2H p p");

        Assert.Equal("p", answer.Call);
        Assert.Equal("Nie wiadomo co zrobić.", answer.Bid.Explanation);
    }


    [Fact]
    public void Q12_two_bids_of_the_pair_make_it_pass_as_well() {
        var system = Build([Node("1C", "12+"), Node("1H", "6+")]);
        var answer = EngineProbe.Ask(system, "K8.A742.KQ983.J6", "1C 1S p 2S X p p 3S p p");

        Assert.Equal("p", answer.Call);
        Assert.Equal("Licytacja karna nie zaimplementowana.", answer.Bid.Explanation);
    }


    [Fact]
    public void Q13_ace_count_of_a_double_loses_to_the_one_of_an_earlier_bid() {
        var latest = Node("X", with: node => node.Aces = 2);
        Build([Node("1C", with: node => node.Aces = 1, next: Node("1H", next: latest))]);

        Assert.Equal(1, latest.Evaluate().Aces);
    }


    [Fact]
    public void Q14_missing_level_equals_any_level_but_only_from_one_side() {
        var hearts = new Bid { Type = BidType.Submit, Color = BidColor.Hearts };

        Assert.True(Call("1H").Equals(hearts));
        Assert.False(hearts.Equals(Call("1H")));
        Assert.False(AuctionRules.Same(Call("1H"), hearts));
    }


    [Fact]
    public void Q15_open_upper_bound_is_enough_for_a_no_trump_game() {
        var answer = EngineProbe.Ask(Build([Node("1C", "12+", c: "3+")]), "8642.8642.8642.2", "1C p");
        Assert.Equal("3NT", answer.Call);
    }


    [Fact]
    public void Q16_defence_sending_to_the_openings_ends_in_a_pass_and_hides_the_other_defences() {
        const string hand = "KQ5.A742.K83.J64";
        var redirect = Node("X", after: "1H", with: node => node.GoToOpenings = true);
        var defence = Node("2C", "12+", after: "1H");

        Assert.Equal("2C", EngineProbe.Ask(Build([Node("1NT", "15-17")], defence), hand, "1H").Call);
        Assert.Equal("p", EngineProbe.Ask(Build([Node("1NT", "15-17")], redirect, defence), hand, "1H").Call);
    }


    [Fact]
    public void Q17_defence_without_interjections_is_read_as_a_second_meaning_of_partners_opening() {
        var opening = Node("1H", "12-17", h: "5+", next: Node("2H"));
        var defence = Node("1H", next: Node("X"));

        Assert.Equal("2H", EngineProbe.Ask(Build([opening]), "K74.Q83.J9432.64", "1H p").Call);

        var exception = Assert.Throws<Exception>(() => EngineProbe.Ask(Build([opening], defence), "K74.Q83.J9432.64", "1H p"));
        Assert.StartsWith("Multiple tree branches possible", exception.Message);
    }

    [Fact]
    public void Q18_two_meanings_continued_by_the_same_bids_are_an_error() {
        var shared = Node("1C", next: Node("1D"));
        var weak = Node("1C", "12-14", with: node => node.ContinuationNodeId = shared.NodeId);
        var strong = Node("1C", "18+", with: node => node.ContinuationNodeId = shared.NodeId);
        var system = Build([weak, strong]);
        system.Roots.Add(new Root { Name = "Konwencje", Bids = [shared] });
        system.AssignParent();
        system.AssignContinuations();

        // Both meanings lead to the very same answer, which is where they should agree rather than collide.
        var exception = Assert.Throws<ArgumentException>(() => EngineProbe.Ask(system, "974.Q83.J9432.64", "1C p"));
        Assert.Equal("An item with the same key has already been added. Key: 1♢", exception.Message);
    }
}
