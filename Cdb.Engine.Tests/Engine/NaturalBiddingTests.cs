using Model.Bidding.AI.Engine;
using Model.Enums;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Engine;

/// <summary>Calls the engine makes on its own once the tree has nothing for the hand.</summary>
public class NaturalBiddingTests {

    private const string Hearts14 = "K83.AQJ52.K83.64";
    private const string Hearts16 = "K83.AQJ52.KQ3.64";


    [Theory]
    [InlineData("K83.AQJ52.KQ3.64", "4H")]   // 16 + 10, nine hearts
    [InlineData("K83.AQ752.K83.64", "4H")]   // 13 + 10, still enough with nine
    [InlineData("K83.AQ752.Q83.64", "p")]    // 12 + 10
    public void Bids_game_in_the_settled_suit_when_strong_enough(string hand, string expected) {
        var raise = Node("3H", "10-12", h: "4+", with: node => node.OutputGameColor = BidColor.Hearts);
        Assert.Equal(expected, Natural(EngineProbe.Ask(Build([Node("1H", "12-17", h: "5+", next: raise)]), hand, "1H p 3H p")));
    }


    [Fact]
    public void Game_forcing_keeps_the_auction_open_with_the_best_fit() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("2C", "12+", c: "4+", with: node => node.GameForcing = true))]);
        Assert.Equal("3C", Natural(EngineProbe.Ask(system, Hearts14, "1H p 2C p")));
    }


    [Fact]
    public void One_round_force_is_answered_with_the_longest_suit() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("1S", "6+", s: "4+", with: node => node.OneRoundForcing = true))]);

        Assert.Equal("2H", Natural(EngineProbe.Ask(system, Hearts14, "1H p 1S p")));
        Assert.Equal("p", Natural(EngineProbe.Ask(system, Hearts14, "1H p 1S 2D")));
    }


    [Fact]
    public void Invites_in_a_major_with_seven_sure_cards() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("1S", "8-10", s: "4+"))]);

        Assert.Equal("2S", Natural(EngineProbe.Ask(system, Hearts16, "1H p 1S p")));
        Assert.Equal("p", Natural(EngineProbe.Ask(system, Hearts14, "1H p 1S p")));
    }


    [Fact]
    public void Claims_no_trump_game_with_points_and_four_cards_everywhere() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("2NT", "13-15", s: "3+", h: "2+", d: "3+", c: "3+"))]);
        Assert.Equal("3NT", Natural(EngineProbe.Ask(system, Hearts14, "1H p 2NT p")));
    }


    [Fact]
    public void Leaves_a_game_that_is_already_bid() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("3NT", "13-15", s: "3+", h: "2+", d: "3+", c: "3+"))]);
        Assert.Equal("p", Natural(EngineProbe.Ask(system, Hearts14, "1H p 3NT p")));
    }


    [Fact]
    public void Moves_out_of_three_no_trump_into_a_nine_card_fit() {
        var system = Build([Node("1S", "12-17", s: "5+", next: Node("3NT", "13-15", s: "4+"))]);
        Assert.Equal("4S", Natural(EngineProbe.Ask(system, "AQJ52.K83.K83.64", "1S p 3NT p")));
    }


    [Fact]
    public void Doubles_opponents_who_outbid_our_game() {
        var system = Build([Node("1H", "12-17", h: "5+", next: Node("3H", "10-12", h: "4+"))]);
        Assert.Equal("X", Natural(EngineProbe.Ask(system, Hearts16, "1H p 3H 4S")));
    }


    [Theory]
    [InlineData("KQ5.73.Q942.K642", "2C")]
    [InlineData("QJ5.73.J942.9642", "p")]
    public void Supports_partner_at_the_two_level_when_the_system_bid_was_taken_away(string hand, string expected) {
        var system = Build([Node("1C", "12+", c: "4+", next: Node("1D", d: "4+"))]);

        Assert.Equal("1D", EngineProbe.Ask(system, hand, "1C p").Call);
        Assert.Equal(expected, Natural(EngineProbe.Ask(system, hand, "1C 1H")));
    }


    [Fact]
    public void Natural_bid_that_means_something_in_the_system_becomes_a_pass() {
        var response = Node("1S", "6+", s: "4+", with: node => node.OneRoundForcing = true, next: Node("2H", "16-17"));
        var answer = EngineProbe.Ask(Build([Node("1H", "12-17", h: "5+", next: response)]), Hearts14, "1H p 1S p");

        Assert.Equal("p", Natural(answer));
        Assert.StartsWith("Odzywka naturalna anulowana", answer.Bid.Explanation);
    }


    [Fact]
    public void Bid_outside_the_system_moves_the_pair_off_the_tree() {
        var answer = EngineProbe.Ask(Build([Node("1S", "12-17", s: "5+", next: Node("2S", "6-9"))]), "AQJ52.K83.K83.64", "1S p 3S p");

        Assert.Equal("4S", Natural(answer));
        Assert.IsType<ExtendedSystemBranch>(Assert.Single(answer.Engine.Branches));
    }


    private static string Natural(Answer answer) {
        Assert.False(answer.Bid.IsFromSystem);
        return answer.Call;
    }
}
