using Cdb.Engine;
using Model.Bidding.AI;

namespace Cdb.EngineTests.Engines;

public abstract class SystemDocumentTests(Func<SolverOptions, IEngineHost> open) : IDisposable {

    private readonly IEngineHost _host = open(new SolverOptions { Enabled = false });

    public static TheoryData<string> Seeds => [.. TestSystem.SeedNames];


    public void Dispose() => _host.Dispose();


    [Theory]
    [MemberData(nameof(Seeds))]
    public void Seed_comes_back_as_it_was_loaded(string name) {
        var json = TestSystem.SeedJson(name);
        var system = _host.LoadSystem(json);

        Assert.True(json == system.Dump(indented: true), "The dumped system differs from the loaded file.");
        Assert.True(system.Dump() == BiddingSystemJson.DumpSystem(BiddingSystemJson.LoadSystem(json)!), "The compact dump differs from the one of Model.");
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
}
