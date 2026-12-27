using Cdb.Engine;
using Cdb.EngineTests.Engines;
using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.AI.Engine;
using Model.Bidding.Bids;
using PlayerPosition = Model.Enums.PlayerPosition;

namespace Cdb.EngineTests;

public sealed record Answer(Bid Bid, BidEngine Engine) {

    public string Call => Notation.Write(Bid);
}

/// <summary>
/// Asks the engine for the next call of the seat on turn, and holds the stateless one to the same answer. The one place the
/// scenarios touch the engine, so pointing them at another implementation means changing this class only.
/// </summary>
public static class EngineProbe {

    /// <summary>
    /// North deals. The engine is asked at every earlier turn of its seat too, and has to make the call the scenario says it made.
    /// </summary>
    public static Answer Ask(BiddingSystem system, string hand, string calls) {
        var history = Notation.Calls(calls);
        var auction = new Model.Bidding.Auction();
        var seat = (PlayerPosition)(history.Length % 4);
        var engine = new BidEngine(Notation.Hand(hand), auction, seat, system, 0);

        auction.Start(PlayerPosition.North);

        foreach (var call in history) {
            if (auction.CurrentBidder != seat) {
                auction.Submit(Notation.Call(call));
                continue;
            }

            var own = engine.Get();
            Assert.Equal(call, Notation.Write(own));
            auction.Submit(own);
        }

        try {
            var answer = engine.Get();
            Assert.All(Stateless(system, hand, auction), ask => Assert.Equal(answer.ToDecision(), ask()));
            return new Answer(answer, engine);
        }
        catch (Exception exception) when (exception is not Xunit.Sdk.XunitException) {
            Assert.All(Stateless(system, hand, auction), ask => {
                var failure = Assert.Throws<EngineException>(() => ask());
                Assert.Equal((EngineError.BiddingFailed, exception.Message), (failure.Error, failure.Message));
            });
            throw;
        }
    }


    /// <summary>The same question for every engine behind the contract.</summary>
    private static IEnumerable<Func<CallDecision>> Stateless(BiddingSystem system, string hand, Model.Bidding.Auction auction) {
        return TestHosts.All.Select(open => (Func<CallDecision>)(() => {
            using var host = open(new SolverOptions { Enabled = false });
            var engine = host.CreateEngine(host.LoadSystem(BiddingSystemJson.DumpSystem(system)));
            return engine.NextCall(Notation.Hand(hand).ToContract(), auction.ToContract());
        }));
    }
}
