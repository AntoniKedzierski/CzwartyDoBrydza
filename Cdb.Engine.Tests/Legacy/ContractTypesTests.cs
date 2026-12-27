using System.Text.Json;
using Cdb.Engine;

namespace Cdb.EngineTests.Legacy;

public class ContractTypesTests {

    private static readonly Hand[] Hands = [.. Enumerable.Range(0, 4).Select(suit => new Hand(Enumerable.Range(suit * 13, 13).Select(Card.FromIndex)))];


    [Theory]
    [InlineData(typeof(CardColor), typeof(Model.Enums.CardColor))]
    [InlineData(typeof(CardValue), typeof(Model.Enums.CardValue))]
    [InlineData(typeof(PlayerPosition), typeof(Model.Enums.PlayerPosition))]
    [InlineData(typeof(BidType), typeof(Model.Enums.BidType))]
    [InlineData(typeof(BidColor), typeof(Model.Enums.BidColor))]
    [InlineData(typeof(Pair), typeof(Model.Enums.Pair))]
    [InlineData(typeof(Vulnerability), typeof(Model.Enums.Vulnerability))]
    [InlineData(typeof(PracticeRole), typeof(Model.Enums.PracticeRole))]
    [InlineData(typeof(BiddingMiss), typeof(Model.DoubleDummy.BiddingMiss))]
    public void Enums_keep_the_names_numbers_and_json_of_model(Type contract, Type model) {
        Assert.Equal(model.Name, contract.Name);
        Assert.Equal(Describe(model), Describe(contract));

        static IEnumerable<string> Describe(Type type) => Enum.GetValues(type).Cast<object>().Select(value => $"{(int)value} {value} {JsonSerializer.Serialize(value, type)}");
    }


    [Fact]
    public void Cards_have_a_stable_index_and_the_labels_of_model() {
        for (var index = 0; index < 52; index++) {
            var card = Card.FromIndex(index);

            Assert.Equal(index, card.Index);
            Assert.Equal(new Model.Card((Model.Enums.CardValue)card.Value, (Model.Enums.CardColor)card.Color).ToString(), card.ToString());
        }
    }


    [Fact]
    public void Hands_compare_by_cards_in_any_order() {
        var cards = Hands[0].Cards;
        Assert.Equal(Hands[0], new Hand(cards.Reverse()));
        Assert.NotEqual(Hands[0], Hands[1]);
    }


    [Fact]
    public void Broken_hands_are_refused() {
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

        Assert.Equal(PlayerPosition.North, auction.Turn);
        Assert.Equal(PlayerPosition.East, longer.Turn);
        Assert.Equal(PlayerPosition.North, longer.SeatOf(1));
        Assert.Single(auction.Calls);
    }


    private static EngineError Error(Func<object> action) => Assert.Throws<EngineException>(action).Error;
}
