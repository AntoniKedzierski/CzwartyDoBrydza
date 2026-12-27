using Model;
using Model.Bidding;
using Model.Enums;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Unit;

public class HandTests {

    [Theory]
    [InlineData("KQ5.A742.K83.J64", 13, 13)]
    [InlineData("AK742.K83.K9.J64", 14, 15)]     // doubleton +1
    [InlineData("AK742.K83.J9.K64", 14, 14)]     // jack in it takes it back
    [InlineData("AK742.K83.Q9.K64", 15, 15)]
    [InlineData("AK742.K83.QJ.K64", 16, 16)]     // both honours still cost one point
    [InlineData("AK742.K832.A.K64", 17, 19)]     // singleton +2
    [InlineData("AK742.K832.K.K64", 16, 16)]
    [InlineData("AK742.K832.Q.K64", 15, 15)]
    [InlineData("AK742.K832.J.K64", 14, 15)]
    [InlineData("AK742.K8432..K64", 13, 16)]     // void +3
    public void Points_with_and_without_shape(string hand, int noTrump, int withShape) {
        Assert.Equal((noTrump, withShape), (Notation.Hand(hand).PointsNt, Notation.Hand(hand).Points));
    }


    [Theory]
    [InlineData("A5432", 1)]
    [InlineData("K5432", 1)]
    [InlineData("K", 0.5)]
    [InlineData("K5", 1)]
    [InlineData("Q", 0)]
    [InlineData("Q5", 0.5)]
    [InlineData("Q54", 1)]
    [InlineData("AKQ", 3)]
    [InlineData("AKQ5", 3)]
    [InlineData("KQ", 1.5)]
    [InlineData("J5432", 0)]
    [InlineData("", 0)]
    public void Stops(string spades, double expected) {
        var others = 13 - spades.Length;
        var hearts = "T9876"[..Math.Min(5, others)];
        var diamonds = "T9876"[..Math.Min(5, others - hearts.Length)];
        var clubs = "T9876"[..(others - hearts.Length - diamonds.Length)];

        Assert.Equal(expected, Notation.Hand($"{spades}.{hearts}.{diamonds}.{clubs}").StopCount(CardColor.Spades));
    }


    [Fact]
    public void Longest_suit_prefers_the_higher_one_on_a_tie() {
        Assert.Equal(CardColor.Hearts, Notation.Hand("K5.A7432.K8.J643").GetLongestColor());
        Assert.Equal(CardColor.Hearts, Notation.Hand("K5.A7432.K8432.J").GetLongestColor());
    }


    [Fact]
    public void Node_matches_points_shape_and_honour_counts() {
        var hand = Notation.Hand("AK742.K83.K9.J64");

        Assert.True(Node("1S", "15", s: "5+", h: "3", d: "-2").Matches(hand));
        Assert.False(Node("1S", "14").Matches(hand));
        Assert.False(Node("1S", s: "6+").Matches(hand));
        Assert.True(Node("1S", with: node => (node.Aces, node.Kings) = (1, 3)).Matches(hand));
        Assert.False(Node("1S", with: node => node.Kings = 2).Matches(hand));
    }


    [Theory]
    [InlineData(1, true)]
    [InlineData(1.5, false)]
    [InlineData(0, false)]
    public void Node_with_stops_asks_for_at_least_that_many(double stops, bool matches) {
        Assert.Equal(matches, Node("1S", with: node => node.HeartsStops = (decimal)stops).Matches(Notation.Hand("AK742.K83.K9.J64")));
    }


    [Fact]
    public void Node_asking_for_zero_stops_wants_none() {
        Assert.True(Node("1S", with: node => node.ClubsStops = 0).Matches(Notation.Hand("AK742.K83.K9.J64")));
    }


    [Fact]
    public void Node_with_figures_requires_and_excludes_cards() {
        var hand = Notation.Hand("AK742.K83.K9.J64");
        var ace = new Card(CardValue.Ace, CardColor.Spades);
        var queen = new Card(CardValue.Queen, CardColor.Spades);

        Assert.True(Node("1S", with: node => node.Figures = new() { [ace] = true, [queen] = false }).Matches(hand));
        Assert.False(Node("1S", with: node => node.Figures = new() { [ace] = false }).Matches(hand));
        Assert.False(Node("1S", with: node => node.Figures = new() { [queen] = true }).Matches(hand));
    }


    [Fact]
    public void Range_comparisons_ask_whether_we_are_sure() {
        var range = new NumberRange(12, 14);

        Assert.True(range >= 12);
        Assert.False(range >= 13);
        Assert.True(range <= 14);
        Assert.False(range <= 13);
        Assert.False(new NumberRange(null, 14) >= 0);
        Assert.False(new NumberRange(12, null) <= 40);
    }


    [Fact]
    public void Ranges_narrow_and_combine() {
        var narrowed = new NumberRange(0, 40);
        narrowed.Narrow(new NumberRange(12, null));
        narrowed.Narrow(new NumberRange(10, 17));

        var combined = new NumberRange(5, 5);
        combined.Combine(new NumberRange(3, 13), 13);

        Assert.Equal("12-17", narrowed.ToString());
        Assert.Equal("8-13", combined.ToString());
    }
}
