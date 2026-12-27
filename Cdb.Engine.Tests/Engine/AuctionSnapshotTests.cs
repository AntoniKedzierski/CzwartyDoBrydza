using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Dealing;
using Model.Enums;

namespace Cdb.EngineTests.Engine;

/// <summary>
/// The auctions four bots bid today, line by line in <c>Snapshots/</c>. A change that is meant to move them is recorded by running
/// the tests once with <c>UPDATE_SNAPSHOTS=1</c>.
/// </summary>
/// <remarks>
/// A line is <c>number|dealer|calls|contract</c>. A call from the system carries the start of its node id, a natural one does not.
/// An auction the engine could not finish ends with the error instead of the contract, cut at the first colon: what follows it is
/// the wording of the bids involved.
/// </remarks>
public class AuctionSnapshotTests {

    private const int Deals = 500;
    private const string Seed = "snapshot";

    public static TheoryData<string> Systems => [.. TestSystem.SeedNames];


    [Theory]
    [MemberData(nameof(Systems))]
    public void Bots_bid_the_recorded_auctions(string name) {
        var system = TestSystem.Seed(name);
        var deals = DealGenerator.Generate(Deals, Seed);
        var actual = deals.Select((deal, index) => Line(system, deal, index)).ToArray();

        Snapshot.Matches(name, actual, index => string.Join("  ", deals[index].Hands.Select(entry => $"{entry.Key} {Notation.Write(entry.Value)}")));
    }


    private static string Line(BiddingSystem system, GeneratedDeal deal, int index) {
        var result = BotAuction.Run(system, deal.Hands, deal.Dealer, index);
        var calls = result.Auction.AuctionHistory.Select(bid => bid is BidNode { IsFromSystem: true } node ? $"{Notation.Write(bid)}:{node.NodeId.ToString()[..8]}" : Notation.Write(bid));
        var end = result.Error == null ? Contract(result.Contract()!) : "! " + result.Error.Split(':')[0];

        return $"{index}|{deal.Dealer.ToString()[0]}|{string.Join(' ', calls)}|{end}";
    }


    private static string Contract(Contract contract) {
        if (contract.Passed) {
            return "passed out";
        }

        var bid = new Bid { Type = BidType.Submit, Value = contract.Value, Color = contract.Color };
        return $"{contract.Player.ToString()[0]} {Notation.Write(bid)}" + (contract.IsRedoubled ? " XX" : contract.IsDoubled ? " X" : "");
    }
}
