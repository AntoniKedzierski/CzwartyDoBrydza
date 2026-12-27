using Cdb.Engine.Documents;

namespace Cdb.Engine.Native.Tests;

/// <summary>What the types of <c>Cdb.EngineStructure</c> decide on their own.</summary>
public class StructureTests {

    private static readonly Hand[] Hands = [.. Enumerable.Range(0, 4).Select(suit => new Hand(Enumerable.Range(suit * 13, 13).Select(Card.FromIndex)))];


    [Fact]
    public void Cards_have_a_stable_index_and_a_label() {
        Assert.All(Enumerable.Range(0, 52), index => Assert.Equal(index, Card.FromIndex(index).Index));
        Assert.Equal(["2♣", "10♢", "K♡", "A♠"], new[] { 0, 21, 37, 51 }.Select(index => Card.FromIndex(index).ToString()));
    }


    [Fact]
    public void Hands_compare_by_cards_in_any_order() {
        Assert.Equal(Hands[0], new Hand(Hands[0].Cards.Reverse()));
        Assert.NotEqual(Hands[0], Hands[1]);
    }


    [Fact]
    public void Broken_cards_and_hands_are_refused() {
        Assert.Equal(EngineError.InvalidHand, Error(() => new Hand(Hands[0].Cards.Take(12))));
        Assert.Equal(EngineError.InvalidHand, Error(() => new Hand(Hands[0].Cards.Take(12).Append(Hands[0].Cards[0]))));
        Assert.Equal(EngineError.InvalidHand, Error(() => new Hand(0x1FFFUL << 40)));
        Assert.Equal(EngineError.InvalidCard, Error(() => new Card((CardValue)13, CardColor.Clubs)));
    }


    [Fact]
    public void Deal_needs_every_card_once() {
        var deal = new Deal(PlayerPosition.East, Hands[0], Hands[1], Hands[2], Hands[3]);

        Assert.Equal(Hands, Enum.GetValues<PlayerPosition>().Select(seat => deal[seat]));
        Assert.Equal(EngineError.InvalidDeal, Error(() => new Deal(PlayerPosition.East, Hands[0], Hands[1], Hands[2], Hands[2])));
        Assert.Equal(EngineError.InvalidDeal, Error(() => new Deal(PlayerPosition.East, Hands[0], Hands[1], Hands[2], default)));
        Assert.Equal(EngineError.InvalidDeal, Error(() => new Deal((PlayerPosition)4, Hands[0], Hands[1], Hands[2], Hands[3])));
    }


    [Theory]
    [InlineData(BidType.Submit, BidColor.Spades, null)]
    [InlineData(BidType.Submit, BidColor.Spades, 0)]
    [InlineData(BidType.Submit, BidColor.Spades, 8)]
    [InlineData(BidType.Submit, BidColor.NoColor, 1)]
    [InlineData(BidType.Submit, (BidColor)6, 1)]
    [InlineData(BidType.Pass, BidColor.Spades, null)]
    [InlineData(BidType.Double, BidColor.NoColor, 1)]
    [InlineData((BidType)4, BidColor.NoColor, null)]
    public void Impossible_calls_are_refused(BidType type, BidColor color, int? level) {
        Assert.Equal(EngineError.InvalidCall, Error(() => new Call(type, color, level)));
    }


    [Fact]
    public void Auction_knows_whose_turn_it_is_and_never_changes() {
        var auction = new Auction(PlayerPosition.West, Call.Pass);
        var longer = auction.With(Call.Bid(1, BidColor.Hearts));

        Assert.Equal((PlayerPosition.North, PlayerPosition.East), (auction.Turn, longer.Turn));
        Assert.Equal(PlayerPosition.North, longer.SeatOf(1));
        Assert.Single(auction.Calls);
    }


    [Fact]
    public void Board_conditions_go_round_by_four() {
        Assert.Equal([PlayerPosition.North, PlayerPosition.East, PlayerPosition.South, PlayerPosition.West, PlayerPosition.North], Enumerable.Range(0, 5).Select(Board.DealerOf));
        Assert.Equal([Vulnerability.None, Vulnerability.NorthSouth, Vulnerability.EastWest, Vulnerability.Both, Vulnerability.None], Enumerable.Range(0, 5).Select(Board.VulnerabilityOf));
    }


    /// <summary>The database and the seed files are written from these types, and the engine writes the same documents itself.</summary>
    [Theory]
    [InlineData("Naturalny")]
    [InlineData("WJ Jassem")]
    public void System_document_survives_a_load_and_a_dump_and_is_the_one_of_the_engine(string name) {
        var json = Recorded.System(name);
        var document = BiddingSystemJson.LoadSystem(json)!;
        using var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        var system = host.LoadSystem(json);

        Assert.Equal(name, system.Name);
        Assert.True(json == BiddingSystemJson.DumpSystem(document, indented: true), "The dumped document differs from the loaded file.");
        Assert.True(json == system.Dump(indented: true), "The system dumped by the engine differs from the loaded file.");
        Assert.True(system.Dump() == BiddingSystemJson.DumpSystem(document), "The compact dumps differ.");
    }


    [Fact]
    public void Figures_are_written_by_card_name() {
        var bid = new BidNode { Figures = new() { [new Card(CardValue.King, CardColor.Hearts)] = false, [new Card(CardValue.Ace, CardColor.Spades)] = true } };
        var json = BiddingSystemJson.DumpSystem(new BiddingSystem { Roots = [new Root { Name = "Otwarcia", Bids = [bid] }] });

        Assert.Contains("\"figures\":{\"Ace.Spades\":true,\"King.Hearts\":false}", json);
        Assert.DoesNotContain("interjections", json);
        Assert.Equal(bid.Figures, BiddingSystemJson.LoadSystem(json)!.Roots[0].Bids[0].Figures);
    }


    private static EngineError Error(Func<object> action) => Assert.Throws<EngineException>(action).Error;
}
