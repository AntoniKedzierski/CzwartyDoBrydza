using System.Text.Json;
using Model;
using Model.Bidding.AI;
using Model.Enums;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Unit;

public class SystemJsonTests {

    public static TheoryData<string> Seeds => [.. SeedNames];


    [Theory]
    [MemberData(nameof(Seeds))]
    public void Seed_survives_a_load_and_a_dump(string name) {
        var json = SeedJson(name);
        Assert.True(json == BiddingSystemJson.DumpSystem(BiddingSystemJson.LoadSystem(json)!, indented: true), "The dumped system differs from the loaded file.");
    }


    [Fact]
    public void Figures_are_written_by_card_name() {
        var node = Node("1S", with: node => node.Figures = new() {
            [new Card(CardValue.King, CardColor.Hearts)] = false,
            [new Card(CardValue.Ace, CardColor.Spades)] = true
        });

        var json = BiddingSystemJson.DumpSystem(Build([node]));
        var loaded = BiddingSystemJson.LoadSystem(json)!.Openings().Bids[0];

        Assert.Contains("\"figures\":{\"Ace.Spades\":true,\"King.Hearts\":false}", json);
        Assert.Equal(["A♠ True", "K♡ False"], loaded.Figures!.Select(figure => $"{figure.Key} {figure.Value}"));
    }


    [Fact]
    public void Unknown_figure_is_an_error() {
        Assert.Throws<JsonException>(() => BiddingSystemJson.LoadSystem("""{"roots":[{"name":"Otwarcia","bids":[{"figures":{"Joker.Spades":true}}]}]}"""));
    }


    [Fact]
    public void Empty_interjections_and_links_stay_out_of_the_json() {
        var json = BiddingSystemJson.DumpSystem(Build([Node("1S", next: Node("2S"))]));

        Assert.DoesNotContain("interjections", json);
        Assert.DoesNotContain("\"parent\"", json);
        Assert.DoesNotContain("\"continuation\"", json);
        Assert.Empty(BiddingSystemJson.LoadSystem(json)!.Openings().Bids[0].Interjections);
    }


    [Fact]
    public void Enums_are_read_from_names_and_numbers() {
        var bids = BiddingSystemJson.LoadSystem("""{"roots":[{"name":"Otwarcia","bids":[{"type":"Submit","color":"Spades"},{"type":1,"color":4}]}]}""")!.Openings().Bids;
        Assert.All(bids, bid => Assert.Equal((BidType.Submit, BidColor.Spades), (bid.Type, bid.Color)));
    }


    [Fact]
    public void Dangling_continuation_is_left_unlinked() {
        var node = Node("1S", with: node => node.ContinuationNodeId = Guid.NewGuid());
        Build([node]);

        Assert.Null(node.Continuation);
        Assert.NotNull(node.ContinuationNodeId);
    }
}
