using Cdb.Engine;
using Model.Bidding;
using Model.Dealing;

namespace Cdb.EngineTests.Legacy;

public class ModelMappingTests {

    [Fact]
    public void Deals_and_whole_auctions_survive_the_way_there_and_back() {
        var system = TestSystem.Seed("WJ Jassem");

        foreach (var generated in DealGenerator.Generate(200, "mapping")) {
            var deal = generated.Hands.ToContract(generated.Dealer);
            var back = deal.ToModel();

            Assert.Equal((int)generated.Dealer, (int)deal.Dealer);
            Assert.Equal(generated.Hands.Values.Select(hand => hand.ToString()), generated.Hands.Keys.Select(seat => back[seat].ToString()));

            var played = BotAuction.Run(system, generated.Hands, generated.Dealer).Auction;
            var auction = played.ToContract();
            var replayed = auction.ToModel();

            Assert.Equal(played.AuctionHistory.Select(bid => bid.ToString()), auction.Calls.Select(call => call.ToString()));
            Assert.Equal(played.AuctionHistory.Select(Notation.Write), replayed.AuctionHistory.Select(Notation.Write));
            Assert.Equal((int)played.CurrentBidder, (int)auction.Turn);
            Assert.Equal(played.CurrentBidder, replayed.CurrentBidder);
        }
    }


    [Fact]
    public void Illegal_auction_says_which_call_is_wrong() {
        var auction = new Cdb.Engine.Auction(PlayerPosition.North, Call.Bid(1, BidColor.Hearts), Call.Bid(1, BidColor.Diamonds));

        var exception = Assert.Throws<EngineException>(() => auction.ToModel());
        Assert.Equal(EngineError.InvalidAuction, exception.Error);
        Assert.StartsWith("Call 2 of the auction, 1♢, cannot be made", exception.Message);
    }


    [Fact]
    public void Call_after_the_end_of_the_auction_is_an_error() {
        var auction = new Cdb.Engine.Auction(PlayerPosition.North, Enumerable.Repeat(Call.Pass, 5));
        Assert.Equal(EngineError.InvalidAuction, Assert.Throws<EngineException>(() => auction.ToModel()).Error);
    }
}
