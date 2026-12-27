using Cdb.Engine;
using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Dealing;

namespace Cdb.EngineTests.Legacy;

public class LoadedSystemTests : IDisposable {

    private readonly EngineHost _host = new(new SolverOptions { Enabled = false });

    public static TheoryData<string> Seeds => [.. TestSystem.SeedNames];


    public void Dispose() => _host.Dispose();


    [Theory]
    [MemberData(nameof(Seeds))]
    public void Shared_by_many_tables_at_once_it_bids_the_same_and_stays_as_loaded(string name) {
        var json = TestSystem.SeedJson(name);
        var system = _host.LoadSystem(json);
        var tree = ((LoadedSystem)system).Tree;
        var deals = DealGenerator.Generate(300, "shared");

        var alone = TestSystem.Seed(name);
        var expected = deals.Select(deal => Auction(alone, deal)).ToArray();
        var actual = deals.AsParallel().AsOrdered().WithDegreeOfParallelism(8).Select(deal => Auction(tree, deal)).ToArray();

        Assert.Equal(expected, actual);
        Assert.All(tree.AllNodes(), node => Assert.True(node.IsFromSystem && node.Explanation == node.Condition));
        Assert.True(json == system.Dump(indented: true), "The dumped system differs from the loaded file.");
        Assert.True(system.Dump() == _host.LoadSystem(system.Dump()).Dump(), "The compact dump does not survive another load.");
    }


    [Fact]
    public void Stored_marks_of_a_bid_come_back_in_the_dump() {
        var node = TestSystem.Node("1S", "12+", with: node => node.Explanation = "own words");
        var system = _host.LoadSystem(BiddingSystemJson.DumpSystem(TestSystem.Build([node])));

        Assert.Contains("\"explanation\":\"own words\"", system.Dump());
        Assert.Contains("\"isFromSystem\":false", system.Dump());
        Assert.DoesNotContain("\"isFromSystem\":true", system.Dump());
    }


    [Fact]
    public void Links_continuations_on_load() {
        var target = TestSystem.Node("1S", next: TestSystem.Node("2S"));
        var source = TestSystem.Node("1S", with: node => node.ContinuationNodeId = target.NodeId);
        var system = TestSystem.Build([TestSystem.Node("1C", next: source), TestSystem.Node("1D", next: target)]);

        var tree = ((LoadedSystem)_host.LoadSystem(BiddingSystemJson.DumpSystem(system))).Tree;
        Assert.Equal(["2S"], tree.Openings().Bids[0].NextBids[0].GetNextBids().Select(Notation.Write));
    }


    [Fact]
    public void Engines_share_the_system_they_were_given() {
        var system = _host.LoadSystem(TestSystem.SeedJson("Naturalny"));

        Assert.Equal("Naturalny", system.Name);
        Assert.Same(system, _host.CreateEngine(system).System);
        Assert.Same(system, _host.CreateEngine(system).System);
    }


    [Theory]
    [InlineData("{", "not valid JSON")]
    [InlineData("null", "null where")]
    [InlineData("""{"roots":null}""", "null where")]
    [InlineData("""{"roots":[{"name":"Otwarcia","bids":[{"nextBids":[null]}]},{"name":"Obrona"}]}""", "null where")]
    [InlineData("""{"roots":[{"name":"Obrona","bids":[]}]}""", "'Otwarcia'")]
    [InlineData("""{"roots":[{"name":"Otwarcia","bids":[]}]}""", "'Obrona'")]
    [InlineData("""{"roots":[{"name":"Otwarcia","bids":[{"figures":{"Joker.Spades":true}}]}]}""", "not valid JSON")]
    public void Broken_system_is_refused_on_load(string json, string reason) {
        var exception = Assert.Throws<EngineException>(() => _host.LoadSystem(json));

        Assert.Equal(EngineError.InvalidSystem, exception.Error);
        Assert.Contains(reason, exception.Message);
    }


    private static string Auction(BiddingSystem system, GeneratedDeal deal) {
        var result = BotAuction.Run(system, deal.Hands, deal.Dealer);
        return string.Join(' ', result.Auction.AuctionHistory.Select(bid => $"{Notation.Write(bid)}:{(bid is BidNode { IsFromSystem: true } node ? node.NodeId : "")}:{bid.Explanation}")) + result.Error;
    }
}
