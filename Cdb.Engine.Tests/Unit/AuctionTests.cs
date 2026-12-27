using Model;
using Model.Bidding;
using Model.Bidding.Bids;
using Model.Enums;
using static Cdb.EngineTests.Notation;

namespace Cdb.EngineTests.Unit;

public class AuctionTests {

    [Theory]
    [InlineData("p p p", false)]
    [InlineData("p p p p", true)]
    [InlineData("1H p p", false)]
    [InlineData("1H p p p", true)]
    [InlineData("p 1H p p", false)]
    [InlineData("1H X p p p", true)]
    public void Ends_after_three_passes(string calls, bool completed) {
        Assert.Equal(completed, Auction(calls).IsCompleted());
    }


    [Fact]
    public void Refuses_a_call_after_the_end_and_an_insufficient_one() {
        Assert.Throws<InvalidOperationException>(() => Auction("1H p p p 1S"));
        Assert.Throws<InvalidOperationException>(() => Auction("1H 1D"));
        Assert.Throws<InvalidOperationException>(() => Auction("1H 1H"));
    }


    [Theory]
    [InlineData("", BidColor.Clubs, 1)]
    [InlineData("p p", BidColor.Clubs, 1)]
    [InlineData("1H", BidColor.Diamonds, 2)]
    [InlineData("1H", BidColor.Hearts, 2)]
    [InlineData("1H", BidColor.Spades, 1)]
    [InlineData("1H X", BidColor.Diamonds, 2)]
    [InlineData("7H", BidColor.Hearts, Model.Bidding.Auction.NoLegalValue)]
    [InlineData("7H", BidColor.NoTrump, 7)]
    public void Lowest_legal_level(string calls, BidColor color, int expected) {
        Assert.Equal(expected, Auction(calls).GetLowestLegalValue(color));
    }


    [Theory]
    [InlineData("", null)]
    [InlineData("1H", "1H")]
    [InlineData("1H p", null)]
    [InlineData("1H p p", "1H")]
    [InlineData("1H X p", null)]
    [InlineData("1H X", "X")]
    [InlineData("1H X XX", "XX")]
    [InlineData("1H 1S p p", "1S")]
    public void Interjection_is_the_last_call_of_an_opponent(string calls, string? expected) {
        var interjection = Auction(calls).GetInterjection();
        Assert.Equal(expected, interjection == null ? null : Write(interjection));
    }


    [Fact]
    public void Pair_sequence_carries_interjections() {
        var sequence = Auction("p 1C p 1H X 2H").GetPlayersSequence(PlayerPosition.East, out var opener);

        Assert.Equal(PlayerPosition.East, opener);
        Assert.Equal(["1C", "1H", "2H"], sequence.Select(Write));
        Assert.Equal([null, null, "X"], sequence.Select(bid => bid.Interjection == null ? null : Write(bid.Interjection)));
    }


    [Fact]
    public void Last_player_bid_can_read_a_pass_as_nothing() {
        var auction = Auction("1H p 2H p p");

        Assert.Equal("p", Write(auction.GetLastPlayerBid(PlayerPosition.North)!));
        Assert.Null(auction.GetLastPlayerBid(PlayerPosition.North, passAsNull: true));
        Assert.Null(auction.GetLastPlayerBid(PlayerPosition.East, passAsNull: true));
        Assert.Equal("2H", Write(auction.GetLastPlayerBid(PlayerPosition.South, passAsNull: true)!));
    }


    [Theory]
    [InlineData("p p p p", "Passed")]
    [InlineData("1H p 2H p 4H p p p", "North 4H")]
    [InlineData("1C p 1H p 2H p 4H p p p", "South 4H")]
    [InlineData("1C 1S X 2S p p X p p p", "East 2S X")]
    [InlineData("1NT X XX p p p", "North 1NT XX")]
    [InlineData("1H X 2H p p p", "North 2H")]
    public void Contract_and_declarer(string calls, string expected) {
        var contract = Auction(calls).GetContract([]);
        var text = contract.Passed
            ? "Passed"
            : $"{contract.Player} {Write(new Bid { Type = BidType.Submit, Value = contract.Value, Color = contract.Color })}"
                + (contract.IsDoubled ? " X" : "") + (contract.IsRedoubled ? " XX" : "");

        Assert.Equal(expected, text);
    }


    [Theory]
    [InlineData("", false, false)]
    [InlineData("1H", true, false)]
    [InlineData("1H p", false, false)]
    [InlineData("1H p p", true, false)]
    [InlineData("1H X", false, true)]
    [InlineData("1H X p", false, false)]
    [InlineData("1H X p p", false, true)]
    [InlineData("1H X XX", false, false)]
    public void Human_doubles_opponents_and_redoubles_their_double(string calls, bool canDouble, bool canRedouble) {
        var legal = AuctionRules.Describe(Auction(calls));

        Assert.Equal((canDouble, canRedouble), (legal.CanDouble, legal.CanRedouble));
        Assert.Equal((canDouble, canRedouble), (AuctionRules.IsLegal(Auction(calls), Call("X")), AuctionRules.IsLegal(Auction(calls), Call("XX"))));
    }


    [Theory]
    [InlineData("")]
    [InlineData("1H")]
    [InlineData("1H X")]
    [InlineData("1H X XX")]
    [InlineData("1H p 3NT p")]
    [InlineData("7S")]
    public void Every_call_a_human_may_make_is_accepted_by_the_auction(string calls) {
        var auction = Auction(calls);
        var all = new[] { "p", "X", "XX" }.Concat(from level in Enumerable.Range(1, 7) from strain in new[] { "C", "D", "H", "S", "NT" } select $"{level}{strain}");

        Assert.All(all.Select(Call).Where(bid => AuctionRules.IsLegal(auction, bid)), bid => Assert.True(bid.IsBidLegal(auction), Write(bid)));
    }
}
