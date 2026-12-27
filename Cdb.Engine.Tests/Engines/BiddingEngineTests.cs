using Cdb.Engine;
using Model.Bidding;
using Model.Bidding.AI;
using Model.Dealing;
using static Cdb.EngineTests.TestSystem;
using Auction = Cdb.Engine.Auction;

namespace Cdb.EngineTests.Engines;

public abstract class BiddingEngineTests(Func<SolverOptions, IEngineHost> open) : IDisposable {

    private readonly IEngineHost _host = open(new SolverOptions { Enabled = false });

    public static TheoryData<string> Seeds => [.. SeedNames];


    public void Dispose() => _host.Dispose();


    /// <summary>The heart of the stateless engine: at any point of an auction it says what the engine that sat through it says.</summary>
    [Theory]
    [MemberData(nameof(Seeds))]
    public void Every_call_of_an_auction_is_found_again_from_the_auction_alone(string name) {
        var engine = _host.CreateEngine(_host.LoadSystem(SeedJson(name)));
        var system = Seed(name);

        Assert.All(DealGenerator.Generate(500, "snapshot").AsParallel(), generated => {
            var expected = BotAuction.Run(system, generated.Hands, generated.Dealer);
            var deal = generated.Hands.ToContract(generated.Dealer);
            var auction = new Auction(deal.Dealer);

            foreach (var bid in expected.Auction.AuctionHistory) {
                var decision = engine.NextCall(deal[auction.Turn], auction);
                Assert.Equal(bid.ToDecision(), decision);
                auction = auction.With(decision.Call);
            }

            if (expected.Error != null) {
                Assert.Equal(expected.Error, Assert.Throws<EngineException>(() => engine.NextCall(deal[auction.Turn], auction)).Message);
            }

            var result = engine.BidOut(deal);
            Assert.Equal(expected.Auction.AuctionHistory.Select(ModelMapping.ToDecision), result.Calls);
            Assert.Equal((expected.Error, expected.Contract()?.ToContract()), (result.Error, result.Contract));
        });
    }


    [Fact]
    public void Hint_follows_the_opening_the_player_chose() {
        var engine = Engine([
            Node("1H", "12-17", h: "5+", next: Node("2H", "6-9", next: Node("4H", "13+"))),
            Node("1NT", "12-14", with: node => node.Priority = -1, next: Node("2H", next: Node("2S")))
        ]);

        Assert.Equal("1NT", Next(engine, "K83.AQJ52.K83.64", ""));
        Assert.Equal("4♡", Hint(engine, "K83.AQJ52.K83.64", "1H p 2H p").Call.ToString());
        Assert.Equal("2♠", Hint(engine, "K83.AQJ52.K83.64", "1NT p 2H p").Call.ToString());
    }


    [Fact]
    public void Hint_follows_the_response_the_player_chose() {
        var engine = Engine([Node("1C", next: [
            Node("1D", next: Node("1H", next: Node("2C"))),
            Node("1S", with: node => node.Priority = 1, next: Node("1NT", next: Node("3NT")))
        ])]);

        Assert.Equal("1D", Next(engine, "K83.AQJ52.K83.64", "1C p"));
        Assert.Equal("3NT", Next(engine, "K83.AQJ52.K83.64", "1C p 1S p 1NT p"));
    }


    [Fact]
    public void Player_who_passed_an_opening_may_still_come_in() {
        var engine = Engine([Node("1C", "12-14")], Node("X", "12+", after: "1H"));

        Assert.Equal("1C", Next(engine, "KQ5.A742.K83.J64", ""));
        Assert.Equal("X", Next(engine, "KQ5.A742.K83.J64", "p 1H p p"));
    }


    [Fact]
    public void Player_who_passed_partners_opening_still_knows_what_it_was() {
        var engine = Engine([Node("1H", "12-17", next: [Node("2H", "6-9"), Node("2S", next: Node("4S"))]), Node("2S", "6-10", next: Node("3S"))]);

        Assert.Equal("2H", Next(engine, "K74.Q83.J9432.64", "1H p"));
        Assert.NotEqual("3S", Next(engine, "K74.Q83.J9432.64", "1H p p 2C 2S p"));
    }


    [Fact]
    public void Own_bid_after_partners_pass_is_not_looked_up_among_his_answers() {
        var answer = Node("2S", next: Node("3C", next: Node("3H")));
        var engine = Engine([Node("1H", next: answer)]);

        // Partner would read 2S as his own answer to 1H, but it was opener who bid it.
        Assert.Null(Hint(engine, "K8374.AQJ52.K8.4", "1H 2D p p 2S p 3C p").NodeId);
    }


    [Fact]
    public void Failure_at_an_earlier_turn_does_not_stop_the_hints() {
        var engine = Engine([Node("1C", "12-14", next: Node("1D")), Node("1C", "18+", next: [Node("1H"), Node("1S", next: Node("1NT", next: Node("3NT")))])]);

        Assert.Throws<EngineException>(() => Next(engine, "K83.AQJ52.K83.64", "1C p"));
        Assert.Equal("3NT", Next(engine, "K83.AQJ52.K83.64", "1C p 1S p 1NT p"));
    }


    /// <summary>One seat says anything the rules allow, the others bid with the engine. It may lose its way, but only in the agreed manner.</summary>
    [Theory]
    [MemberData(nameof(Seeds))]
    public void Hints_survive_a_player_who_bids_at_random(string name) {
        var engine = _host.CreateEngine(_host.LoadSystem(SeedJson(name)));
        var hints = 0;

        Assert.All(DealGenerator.Generate(300, "random player").Select((generated, index) => (generated, index)).AsParallel(), entry => {
            var random = DealRandom.ForDeal("random calls", entry.index);
            var deal = entry.generated.Hands.ToContract(entry.generated.Dealer);
            var auction = new Auction(deal.Dealer);

            while (_host.DescribeAuction(auction) is { Completed: false } status && auction.Calls.Count < BotAuction.MaxBids) {
                CallDecision? advice = null;
                try {
                    advice = engine.NextCall(deal[auction.Turn], auction);
                }
                catch (EngineException exception) {
                    Assert.Equal(EngineError.BiddingFailed, exception.Error);
                }

                var call = advice?.Call ?? Call.Pass;
                if (auction.Turn == PlayerPosition.South) {
                    Interlocked.Increment(ref hints);
                    var levels = status.Legal.MinimumLevel.Where(entry => entry.Value <= 7).ToArray();
                    if (levels.Length > 0 && random.Next(3) > 0) {
                        var (color, level) = levels[random.Next(levels.Length)];
                        call = Call.Bid(level, color);
                    }
                }

                auction = auction.With(call);
                engine.Explain(auction);
                engine.Check(deal[auction.SeatOf(auction.Calls.Count - 1)], auction);
            }
        });

        Assert.True(hints > 300);
    }


    [Fact]
    public void Explains_the_last_call() {
        var engine = Engine([Node("1H", "12-17", next: Node("2H", "6-9", with: node => node.Convention = "Raise"))]);

        Assert.Equal(new CallMeaning(true, "1H 12-17"), engine.Explain(Play("1H")));
        Assert.Equal(new CallMeaning(true, "2H 6-9 ⟨Raise⟩"), engine.Explain(Play("1H p 2H")));
        Assert.Equal(new CallMeaning(false, "Pas."), engine.Explain(Play("1H p")));
        Assert.False(engine.Explain(Play("1H p 3H")).IsFromSystem);
        Assert.Equal(EngineError.InvalidAuction, Assert.Throws<EngineException>(() => engine.Explain(Play(""))).Error);
    }


    [Fact]
    public void Warns_about_a_bid_the_hand_cannot_make() {
        var engine = Engine([Node("1H", "12-17", h: "5+"), Node("1NT", "15-17"), Node("1NT", "12-14", with: node => node.IsDisabled = true)]);
        var hand = Notation.Hand("K83.AQJ52.K83.64").ToContract();

        Assert.Null(engine.Check(hand, Play("1H")));
        Assert.Null(engine.Check(hand, Play("p")));

        var promised = engine.Check(hand, Play("1NT"))!;
        Assert.Equal(("1NT 15-17", "1♡"), (promised.Promised, promised.Suggested!.Call.ToString()));

        var unknown = engine.Check(hand, Play("3C"))!;
        Assert.Equal((null, "1♡"), (unknown.Promised, unknown.Suggested!.Call.ToString()));
    }


    [Fact]
    public void Natural_bid_the_engine_would_make_is_no_reason_for_a_warning() {
        var engine = Engine([Node("1H", "12-17", h: "5+", next: Node("1S", "8-10", s: "4+"))]);
        var hand = Notation.Hand("K83.AQJ52.KQ3.64").ToContract();

        Assert.Null(engine.Check(hand, Play("1H p 1S p 2S")));
        Assert.NotNull(engine.Check(hand, Play("1H p 1S p 3S")));
    }


    [Fact]
    public void Gives_up_where_the_bots_do() {
        Assert.Equal(BotAuction.MaxBids, IBiddingEngine.MaxCalls);
    }


    [Fact]
    public void Refuses_a_finished_auction_and_an_empty_hand() {
        var engine = Engine([Node("1H")]);

        Assert.Equal(EngineError.InvalidAuction, Assert.Throws<EngineException>(() => Next(engine, "K83.AQJ52.K83.64", "p p p p")).Error);
        Assert.Equal(EngineError.InvalidHand, Assert.Throws<EngineException>(() => engine.NextCall(default, Play(""))).Error);
    }


    [Theory]
    [InlineData("", false, null)]
    [InlineData("p p p p", true, null)]
    [InlineData("1H X", false, "North 1♡ X")]
    [InlineData("1C p 1H p 4H p p p", true, "South 4♡")]
    public void Describes_where_the_auction_stands(string calls, bool completed, string? contract) {
        var status = _host.DescribeAuction(Play(calls));
        Assert.Equal((completed, contract), (status.Completed, status.Contract == null ? null : $"{status.Contract.Declarer} {status.Contract}"));
    }


    [Theory]
    [InlineData("")]
    [InlineData("1H")]
    [InlineData("1H X")]
    [InlineData("1H X p")]
    [InlineData("7S")]
    public void Allows_exactly_what_the_rules_allow_a_person(string calls) {
        var legal = _host.DescribeAuction(Play(calls)).Legal;
        var all = new[] { Call.Pass, Call.Double, Call.Redouble }.Concat(from level in Enumerable.Range(1, 7) from color in TrickTable.Denominations select Call.Bid(level, color));

        Assert.All(all, call => Assert.Equal(AuctionRules.IsLegal(Notation.Auction(calls), call.ToModel()), legal.Allows(call)));
    }


    private IBiddingEngine Engine(Model.Bidding.Bids.BidNode[] openings, params Model.Bidding.Bids.BidNode[] defences) {
        return _host.CreateEngine(_host.LoadSystem(BiddingSystemJson.DumpSystem(Build(openings, defences))));
    }


    private static Auction Play(string calls) => Notation.Auction(calls).ToContract();

    private static CallDecision Hint(IBiddingEngine engine, string hand, string calls) => engine.NextCall(Notation.Hand(hand).ToContract(), Play(calls));

    private static string Next(IBiddingEngine engine, string hand, string calls) => Notation.Write(Hint(engine, hand, calls).Call.ToModel());
}
