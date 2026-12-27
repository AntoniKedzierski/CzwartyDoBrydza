using System.IO.Compression;
using Cdb.Engine;
using Cdb.Engine.Native;
using Cdb.Server.Configuration;
using Cdb.Server.Contracts;
using Cdb.Server.Services;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;

namespace Cdb.Server.Tests;

/// <summary>Whole games for three, played against the real engine and solver.</summary>
public sealed class TrioSessionTests : IDisposable {

    private const int Bot = 3;

    private static readonly PracticeStoredBid Pass = new(BidType.Pass, BidColor.NoColor, null);

    private readonly NativeEngineHost _host = new();
    private readonly DoubleDummyService _solver;
    private readonly IBiddingEngine _engine;
    private readonly Guid[] _people = [Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid()];


    public TrioSessionTests() {
        _solver = new DoubleDummyService(_host, Options.Create(new AnalysisOptions()), NullLogger<DoubleDummyService>.Instance);

        using var reader = new StreamReader(new GZipStream(typeof(TrioSessionTests).Assembly.GetManifestResourceStream("Naturalny.json.gz")!, CompressionMode.Decompress));
        _engine = _host.CreateEngine(_host.LoadSystem(reader.ReadToEnd()));
    }


    public void Dispose() {
        _solver.Dispose();
        _host.Dispose();
    }


    [Fact]
    public void Starts_when_three_people_with_a_system_are_ready() {
        var session = new TrioSession(_host, _people[0], "A", 3);
        Assert.NotNull(session.SetReady(_people[0], true));
        Assert.Null(session.Join(_people[1], "B"));
        Assert.Null(session.Join(_people[2], "C"));
        Assert.NotNull(session.Join(Guid.NewGuid(), "D"));

        foreach (var person in _people) {
            Assert.Equal(TrioPhase.Lobby, View(session, 0).Phase);
            Assert.Null(session.ChooseSystem(person, Guid.NewGuid(), _engine));
            Assert.Null(session.SetReady(person, true));
        }

        var state = View(session, 0);
        Assert.Equal((TrioPhase.Cards, 4), (state.Phase, state.Players.Count));
        Assert.Equal([0, 1, 2, 3], state.Deal!.Players.Order());
        Assert.NotNull(session.SetRounds(_people[0], 6));
    }


    [Fact]
    public void The_bot_gets_the_cards_nobody_else_has() {
        var session = Started(3);
        var hands = _host.GenerateDeals(1, "hands")[0];

        Enter(session, hands);

        var state = View(session, 0);
        Assert.Equal(TrioPhase.Auction, state.Phase);
        Assert.Equal(13, state.Deal!.Hand!.Cards.Count);
        Assert.Null(state.Deal.Result);
    }


    [Fact]
    public void A_card_entered_twice_goes_back_to_those_who_have_it() {
        var session = Started(3);
        var deal = _host.GenerateDeals(1, "twice")[0];
        Assert.Null(session.EnterCards(_people[0], deal.North));
        Assert.Null(session.EnterCards(_people[1], deal.North));
        Assert.Null(session.EnterCards(_people[2], deal.South));

        Assert.Equal(TrioPhase.Cards, View(session, 0).Phase);
        Assert.Equal([false, false, true], View(session, 0).Players.Take(3).Select(player => player.Ready));
        Assert.NotNull(View(session, 0).Deal!.Problem);
        Assert.Null(View(session, 2).Deal!.Problem);

        Assert.Null(session.EnterCards(_people[0], deal.North));
        Assert.Null(session.EnterCards(_people[1], deal.East));
        Assert.Equal(TrioPhase.Auction, View(session, 0).Phase);
    }


    [Fact]
    public async Task Games_follow_the_rules_whoever_declares() {
        var seen = new HashSet<string>();

        foreach (var game in Enumerable.Range(0, 12)) {
            var session = Started(6);
            var deals = _host.GenerateDeals(6, $"game {game}");
            var partners = new List<int>();

            for (var round = 0; round < 6; round++) {
                var before = View(session, 0).Deal!;
                Assert.Equal((round + 1, Board.DealerOf(round), Board.TournamentVulnerabilityOf(round)), (before.Number, before.Dealer, before.Vulnerability));
                partners.Add(before.Players[(before.Players.ToList().IndexOf(Bot) + 2) % 4]);

                Enter(session, deals[round]);
                BidOut(session, stubborn: game % 3);

                if (View(session, 0).Phase == TrioPhase.Play) {
                    seen.Add(CheckPlay(session, before));
                    var play = View(session, 0).Deal!.Play!;
                    var declarer = play.Players[(int)play.Declarer];
                    Assert.NotNull(session.EnterTricks(_people[(declarer + 1) % 3], 9));
                    Assert.Null(session.EnterTricks(_people[declarer], 5 + round));
                }

                await session.ScoreAsync(_solver);
                CheckScore(session, before);
                Assert.Equal(round == 5, session.NextDeal(_people[0]) != null);
            }

            // Everybody has the bot once in three deals, and in the same order again.
            Assert.Equal([0, 1, 2], partners.Take(3).Order());
            Assert.Equal(partners.Take(3), partners.Skip(3));
            Assert.True(session.IsOver);
            Assert.Equal(6, View(session, 0).History.Count);
            Assert.Equal(0, View(session, 0).Players.Sum(player => player.Points));
        }

        Assert.Equal(["declares", "dummy", "leads", "second"], seen.Order());
    }


    [Fact]
    public async Task The_declarer_may_correct_the_tricks() {
        var session = Started(1);
        Enter(session, _host.GenerateDeals(1, "game 0")[0]);
        BidOut(session, stubborn: 1);
        var play = View(session, 0).Deal!.Play!;
        var declarer = _people[play.Players[(int)play.Declarer]];

        Assert.Null(session.EnterTricks(declarer, 13));
        await session.ScoreAsync(_solver);
        var first = View(session, 0).Deal!.Result!;
        Assert.Null(session.EnterTricks(declarer, 0));
        await session.ScoreAsync(_solver);
        var second = View(session, 0).Deal!.Result!;

        Assert.Equal((13, 0), (first.Tricks, second.Tricks));
        Assert.NotEqual(first.Score, second.Score);
        Assert.Equal(first.SolvedScore, second.SolvedScore);
        Assert.Single(View(session, 0).History);
    }


    [Fact]
    public async Task Four_passes_are_scored_against_par() {
        for (var index = 0; ; index++) {
            var session = Started(1);
            Enter(session, _host.GenerateDeals(1, $"weak bot {index}")[0]);

            while (View(session, 0).Deal!.Waiting is PlayerPosition seat) {
                Assert.Null(session.Bid(_people[View(session, 0).Deal!.Players[(int)seat]], Pass));
            }

            if (View(session, 0).Phase == TrioPhase.Play) {
                continue;
            }

            await session.ScoreAsync(_solver);
            var result = View(session, 0).Deal!.Result!;
            Assert.Equal((null, 0, 0), (result.Tricks, result.Score, result.SolvedScore));
            Assert.All(result.Points, points => Assert.Equal((0, Math.Abs(_host.Imps(result.ParScore))), (points.Play, Math.Abs(points.Auction))));
            return;
        }
    }


    [Fact]
    public void The_host_can_go_back_to_the_cards() {
        var session = Started(3);
        var before = View(session, 0).Deal!;
        Enter(session, _host.GenerateDeals(1, "again")[0]);
        BidOut(session, stubborn: 1);

        Assert.NotNull(session.RestartDeal(_people[1]));
        Assert.Null(session.RestartDeal(_people[0]));

        var state = View(session, 0);
        Assert.Equal((TrioPhase.Cards, 1), (state.Phase, state.Deal!.Number));
        Assert.Equal(before.Players, state.Deal.Players);
        Assert.NotNull(state.Deal.Hand);
        Assert.Empty(state.Deal.Bidding);
    }


    /// <summary>What the bot was to be, once it is checked that the right person has taken its place.</summary>
    private string CheckPlay(TrioSession session, TrioDeal before) {
        var state = View(session, 0);
        var play = state.Deal!.Play!;
        var bot = (PlayerPosition)before.Players.ToList().IndexOf(Bot);

        Assert.Equal(Bot, play.Players[(int)play.Dummy]);
        Assert.Null(play.Contract.PairPoints);
        Assert.Equal(bot == play.Leader, play.Lead != null);

        if (bot == play.Dummy) {
            Assert.Equal((null, null), (play.Moved, play.MovedTo));
            Assert.Equal(before.Players, play.Players);
            return "dummy";
        }

        Assert.Equal((before.Players[(int)play.Dummy], bot), (play.Moved, play.MovedTo));
        Assert.Equal(2, before.Players.Zip(play.Players).Count(pair => pair.First != pair.Second));

        var hand = View(session, play.Moved!.Value).Deal!.Hand!;
        Assert.Equal(bot, hand.Position);
        Assert.True(play.Lead == null || hand.Cards.Contains(play.Lead));
        return bot == play.Declarer ? "declares" : bot == play.Leader ? "leads" : "second";
    }


    private void CheckScore(TrioSession session, TrioDeal before) {
        var deal = View(session, 0).Deal!;
        var result = deal.Result!;
        var played = deal.Play?.Players ?? before.Players;
        var (auction, play) = (_host.Imps(result.SolvedScore - result.ParScore), _host.Imps(result.Score - result.SolvedScore));

        for (var seat = 0; seat < 4; seat++) {
            var sign = seat % 2 == 0 ? 1 : -1;
            Assert.Equal(sign * auction, result.Points[before.Players[seat]].Auction);
            Assert.Equal(sign * play, result.Points[played[seat]].Play);
        }
    }


    /// <summary>People follow the engine, and a stubborn one never lets the auction be passed out.</summary>
    private void BidOut(TrioSession session, int stubborn) {
        while (View(session, 0).Deal!.Waiting is PlayerPosition seat) {
            var state = View(session, 0).Deal!;
            var person = state.Players[(int)seat];
            var hand = new Hand(View(session, person).Deal!.Hand!.Cards.Select(card => new Card(card.Value, card.Color)));
            var calls = state.Bidding.Select(bid => bid.Type == BidType.Submit ? new Call(bid.Type, bid.Color, bid.Value) : new Call(bid.Type));
            var call = Call.Pass;

            if (person == stubborn && state.Bidding.Count < 4 && state.Legal!.MinimumLevel[BidColor.NoTrump] <= 2) {
                call = Call.Bid(state.Legal.MinimumLevel[BidColor.NoTrump], BidColor.NoTrump);
            }
            else {
                try {
                    call = _engine.NextCall(hand, new Auction(state.Dealer, calls)).Call;
                }
                catch (EngineException) {
                    // Passes.
                }
            }

            if (session.Bid(_people[person], new PracticeStoredBid(call.Type, call.Color, call.Level)) != null) {
                Assert.Null(session.Bid(_people[person], Pass));
            }
        }

        Assert.Null(View(session, 0).Deal!.Error);
    }


    private void Enter(TrioSession session, Deal deal) {
        var players = View(session, 0).Deal!.Players;
        for (var person = 0; person < 3; person++) {
            Assert.Null(session.EnterCards(_people[person], deal[(PlayerPosition)players.ToList().IndexOf(person)]));
        }
    }


    private TrioSession Started(int rounds) {
        var session = new TrioSession(_host, _people[0], "A", rounds);
        session.Join(_people[1], "B");
        session.Join(_people[2], "C");

        foreach (var person in _people) {
            session.ChooseSystem(person, Guid.NewGuid(), _engine);
            Assert.Null(session.SetReady(person, true));
        }

        return session;
    }


    private TrioState View(TrioSession session, int person) => session.StateFor(_people[person], [], _ => true)!;
}
