using Cdb.Engine.Documents;

namespace Cdb.Engine.Native.Tests;

/// <summary>Systems, engines and auctions on their way over the C ABI and back.</summary>
public sealed class BiddingTests : IDisposable {

    private const string Hearts14 = "K83.AQJ52.K83.64";

    private readonly NativeEngineHost _host = new(new SolverOptions { Enabled = false });


    public void Dispose() => _host.Dispose();


    [Theory]
    [InlineData("Naturalny")]
    [InlineData("WJ Jassem")]
    public void Bots_bid_the_recorded_auctions(string name) {
        var engine = _host.CreateEngine(_host.LoadSystem(Recorded.System(name)));
        var deals = _host.GenerateDeals(500, "snapshot");

        Assert.Equal(Recorded.Lines(name), deals.AsParallel().AsOrdered().Select((deal, index) => Line(index, deal, engine.BidOut(deal))));
    }


    [Fact]
    public void Every_bid_crosses_in_both_directions() {
        foreach (var color in TrickTable.Denominations) {
            for (var level = 1; level <= 7; level++) {
                var auction = new Auction(PlayerPosition.East, Call.Bid(level, color));
                Assert.Equal(new Contract(PlayerPosition.East, level, color, false, false), _host.DescribeAuction(auction).Contract);

                var engine = Engine([Bid($"{level}{(color == BidColor.NoTrump ? "NT" : color.ToString()[..1])}", "zawsze")]);
                Assert.Equal(Call.Bid(level, color), engine.NextCall(Recorded.Hand(Hearts14), Recorded.Auction("")).Call);
            }
        }
    }


    [Fact]
    public void Names_the_opening_lead() {
        var engine = Engine([Bid("1NT", "zawsze")]);
        var hand = Recorded.Hand("K9742.853.Q6.J84");

        Assert.Equal(new Card(CardValue.Four, CardColor.Spades), engine.OpeningLead(hand, Recorded.Auction("1NT p 3NT p p p")));
        Assert.Equal(EngineError.InvalidAuction, Assert.Throws<EngineException>(() => engine.OpeningLead(hand, Recorded.Auction("1NT p"))).Error);
    }


    [Theory]
    [InlineData("", false, null)]
    [InlineData("p p p p", true, null)]
    [InlineData("1H X", false, "North 1♡ X")]
    [InlineData("1H X XX", false, "North 1♡ XX")]
    [InlineData("1C p 1H p 4H p p p", true, "South 4♡")]
    public void Describes_where_the_auction_stands(string calls, bool completed, string? contract) {
        var status = _host.DescribeAuction(Recorded.Auction(calls));
        Assert.Equal((completed, contract), (status.Completed, status.Contract == null ? null : $"{status.Contract.Declarer} {status.Contract}"));
    }


    [Fact]
    public void Says_what_may_be_called() {
        var afterBid = _host.DescribeAuction(Recorded.Auction("1H")).Legal;
        Assert.Equal([2, 2, 2, 1, 1], TrickTable.Denominations.Select(color => afterBid.MinimumLevel[color]));
        Assert.Equal((true, false), (afterBid.CanDouble, afterBid.CanRedouble));
        Assert.Equal((true, false, false), (afterBid.Allows(Recorded.Call("1S")), afterBid.Allows(Recorded.Call("1D")), afterBid.Allows(Call.Redouble)));

        var afterDouble = _host.DescribeAuction(Recorded.Auction("1H X")).Legal;
        Assert.Equal((false, true), (afterDouble.CanDouble, afterDouble.CanRedouble));
    }


    [Fact]
    public void Decision_says_which_bid_it_is_and_why() {
        var raise = Bid("2H", "6-9 PC, zażółć gęślą jaźń ♥", node => node.Convention = "Podniesienie");
        var opening = Bid("1H", "12-17 PC", node => node.NextBids = [raise]);
        var engine = Engine([opening]);

        Assert.Equal(new CallDecision(Recorded.Call("1H"), opening.NodeId, null, "12-17 PC"), Next(engine, Hearts14, ""));
        Assert.Equal(new CallDecision(Recorded.Call("2H"), raise.NodeId, "Podniesienie", raise.Condition), Next(engine, Hearts14, "1H p"));

        var natural = Next(Engine([]), Hearts14, "");
        Assert.Equal((Call.Pass, null, false), (natural.Call, natural.NodeId, natural.IsFromSystem));
        Assert.NotNull(natural.Explanation);
    }


    [Fact]
    public void Explains_the_last_call() {
        var engine = Engine([Bid("1H", "12-17 PC")]);

        Assert.Equal(new CallMeaning(true, "12-17 PC"), engine.Explain(Recorded.Auction("1H")));
        Assert.Equal(new CallMeaning(false, "Pas."), engine.Explain(Recorded.Auction("1H p")));
    }


    [Fact]
    public void Warns_with_a_suggestion_when_it_has_one() {
        var strong = Bid("1NT", "15-17 PC", node => node.PointsRange = new NumberRange { Lower = 15, Upper = 17 });
        var engine = Engine([Bid("1H", "12-17 PC"), strong]);
        var hand = Recorded.Hand(Hearts14);

        Assert.Null(engine.Check(hand, Recorded.Auction("1H")));

        var warning = engine.Check(hand, Recorded.Auction("1NT"))!;
        Assert.Equal(("15-17 PC", Recorded.Call("1H")), (warning.Promised, warning.Suggested!.Call));
        Assert.Null(engine.Check(hand, Recorded.Auction("3C"))!.Promised);
    }


    [Fact]
    public void Warns_without_a_suggestion_when_the_engine_is_lost() {
        // Two meanings of 1C, each with its own answer.
        var engine = Engine([Bid("1C", "a", node => node.NextBids = [Bid("1D", "b")]), Bid("1C", "c", node => node.NextBids = [Bid("1H", "d")])]);
        var hand = Recorded.Hand(Hearts14);

        Assert.Equal(EngineError.BiddingFailed, Assert.Throws<EngineException>(() => engine.NextCall(hand, Recorded.Auction("1C p"))).Error);
        Assert.Equal(new CallWarning(null, null), engine.Check(hand, Recorded.Auction("1C p 3S")));
    }


    [Fact]
    public void Failed_auction_is_an_answer_and_not_an_exception() {
        var openings = new[] { Bid("1C", "a", node => node.NextBids = [Bid("1D", "b")]), Bid("1C", "c", node => node.NextBids = [Bid("1H", "d")]) };
        var result = Engine(openings).BidOut(_host.GenerateDeals(1, "failure")[0]);

        Assert.StartsWith("Multiple tree branches possible", result.Error);
        Assert.Null(result.Contract);
        Assert.Equal(["1C", "p"], result.Calls.Select(call => Recorded.Write(call.Call)));
    }


    [Fact]
    public void Errors_keep_their_code_and_message() {
        var engine = Engine([]);
        var hand = Recorded.Hand(Hearts14);

        Refused(EngineError.InvalidAuction, "Call 2 of the auction, 1♢, cannot be made: Illegal bid!", () => _host.DescribeAuction(Recorded.Auction("1H 1D")));
        Refused(EngineError.InvalidAuction, "The auction is already over.", () => engine.NextCall(hand, Recorded.Auction("p p p p")));
        Refused(EngineError.InvalidAuction, "Nobody", () => engine.Explain(Recorded.Auction("")));
        Refused(EngineError.InvalidHand, "empty", () => engine.NextCall(default, Recorded.Auction("")));
        Refused(EngineError.InvalidSystem, "not valid JSON", () => _host.LoadSystem("{"));
        Refused(EngineError.InvalidSystem, "'Obrona'", () => _host.LoadSystem("""{"roots":[{"name":"Otwarcia","bids":[]}]}"""));
        Refused(EngineError.BiddingFailed, "did not finish", () => engine.NextCall(hand, new Auction(PlayerPosition.North, Enumerable.Repeat(Call.Pass, 63))));
    }


    [Fact]
    public void Finds_the_bids_that_can_be_practised() {
        var opening = Bid("1NT", "15-17 PC", node => (node.Convention, node.Description) = ("Silne BA", "opis"));
        var defence = Bid("X", "kontra", node => node.Interjections = [Plain("1H"), Plain("1S")]);
        var system = Load([opening], [defence]);

        var found = system.FindOpening(opening.NodeId)!;
        Assert.Equal((opening.NodeId, "1NT", "15-17 PC", "Silne BA", "opis"), (found.NodeId, found.Call.ToString(), found.Condition, found.Convention, found.Description));
        Assert.Empty(found.Interjections);
        Assert.Equal(["1♡", "1♠"], system.FindDefence(defence.NodeId)!.Interjections.Select(call => call.ToString()));

        Assert.Null(system.FindDefence(opening.NodeId));
        Assert.Null(system.FindOpening(Guid.NewGuid()));
        Assert.Equal((true, false, false), (system.HasConvention("silne-ba"), system.HasConvention("Stayman"), system.HasConvention("")));
    }


    [Fact]
    public void Practice_deals_are_the_recorded_ones() {
        var engine = _host.CreateEngine(_host.LoadSystem(Recorded.System("WJ Jassem")));

        Assert.All(Recorded.Lines("Practice"), line => {
            var (request, expected) = (line.Split('|')[0].Split(' ', 5), line.Split('|')[1]);
            var found = engine.DealForPractice(new PracticeRequest {
                Seed = request[0],
                Index = int.Parse(request[1]),
                Role = Enum.Parse<PracticeRole>(request[2]),
                Seats = [.. request[3].Select(letter => Enum.GetValues<PlayerPosition>().First(seat => seat.ToString()[0] == letter))],
                OpeningId = Value("opening") is string opening ? Guid.Parse(opening) : null,
                DefenceId = Value("defence") is string defence ? Guid.Parse(defence) : null,
                Convention = Value("convention")
            })!;

            Assert.Equal(expected, $"{Recorded.Initial<PlayerPosition>(found.Seat)} {Recorded.Initial<PlayerPosition>(found.Deal.Dealer)} {Recorded.Write(found.Deal)}");

            string? Value(string kind) => request[4].StartsWith(kind + ':') ? request[4][(kind.Length + 1)..] : null;
        });
    }


    [Fact]
    public void Practice_request_that_cannot_be_met_is_refused_or_finds_nothing() {
        var impossible = Bid("1S", "niemożliwe", node => (node.SpadesCardRange, node.HeartsCardRange) = (new NumberRange { Lower = 7 }, new NumberRange { Lower = 7 }));
        var engine = Engine([impossible]);

        Assert.Null(engine.DealForPractice(new PracticeRequest { OpeningId = impossible.NodeId }));
        Assert.NotNull(engine.DealForPractice(new PracticeRequest()));
        Refused(EngineError.InvalidRequest, "Żółw", () => engine.DealForPractice(new PracticeRequest { Convention = "Żółw" })!);
        Refused(EngineError.InvalidRequest, "Nobody", () => engine.DealForPractice(new PracticeRequest { Seats = [] })!);
        Refused(EngineError.InvalidRequest, "four seats", () => engine.DealForPractice(new PracticeRequest { Seats = [.. Enumerable.Repeat(PlayerPosition.South, 5)] })!);
    }


    [Fact]
    public void Engine_outlives_the_host_it_came_from() {
        var host = new NativeEngineHost(new SolverOptions { Enabled = false });
        var system = host.LoadSystem(Recorded.System("Naturalny"));
        var engine = host.CreateEngine(system);
        host.Dispose();
        host.Dispose();

        Assert.Same(system, engine.System);
        Assert.NotEmpty(engine.BidOut(_host.GenerateDeals(1)[0]).Calls);
        Assert.Throws<ObjectDisposedException>(() => host.CreateEngine(system));
    }


    [Fact]
    public void Editor_reports_the_recorded_issues() {
        var editor = new NativeSystemEditor();
        foreach (var name in new[] { "Naturalny", "WJ Jassem" }) {
            var issues = editor.Validate(BiddingSystemJson.LoadSystem(Recorded.System(name))!);
            Assert.Equal(Recorded.Lines($"{name} issues"), issues.Select(issue => string.Join(" | ",
                issue.Path, issue.NodeId, issue.ConventionContext, issue.Message, issue.Repair is { } repair ? $"{repair.Field} {repair.Bound} {repair.Value}" : "", issue.ConditionRepair)));
        }
    }


    [Fact]
    public void Editor_generates_a_tree_and_reports_what_it_overwrote() {
        var editor = new NativeSystemEditor();
        var rule = new SystemRule { Bid = new RuleBid { Suits = SuitSet.Majors }, PointsRange = new NumberRange { Lower = 12 } };
        var empty = Document([], []);

        var generated = editor.Generate(empty, [rule]);
        Assert.Empty(empty.Roots[0].Bids);
        Assert.Empty(generated.Conflicts);
        Assert.Equal([BidColor.Hearts, BidColor.Spades], generated.System.Roots[0].Bids.Select(bid => bid.Color));

        var hearts = generated.System.Roots[0].Bids[0];
        hearts.PointsRange = new NumberRange { Lower = 11 };
        rule.PointsRange = new NumberRange { Lower = 13 };
        generated.System.Details = new SystemDetails { Leads = "odmienny" };
        var again = editor.Generate(generated.System, [rule]);
        Assert.Equal([new GeneratorConflict(hearts.NodeId, "1♡")], again.Conflicts);
        Assert.Equal(13, again.System.Roots[0].Bids[0].PointsRange!.Lower);
        Assert.Equal("odmienny", again.System.Details?.Leads);
    }


    [Fact]
    public void Editor_refuses_a_document_with_a_hole() {
        var editor = new NativeSystemEditor();
        var broken = Document([null!], []);

        Refused(EngineError.InvalidSystem, "null", () => editor.Validate(broken));
        Refused(EngineError.InvalidSystem, "null", () => editor.Generate(broken, []));
    }


    private static string Line(int index, Deal deal, BiddingResult result) {
        var calls = result.Calls.Select(call => Recorded.Write(call.Call) + (call.NodeId is Guid id ? $":{id.ToString()[..8]}" : ""));
        var contract = result.Contract;
        var end = result.Error != null ? $"! {result.Error.Split(':')[0]}"
            : contract == null ? "passed out"
            : $"{Recorded.Initial<PlayerPosition>(contract.Declarer)} {Recorded.Write(Call.Bid(contract.Level, contract.Color))}{(contract.IsDoubled ? " X" : contract.IsRedoubled ? " XX" : "")}";

        return $"{index}|{Recorded.Initial<PlayerPosition>(deal.Dealer)}|{string.Join(' ', calls)}|{end}";
    }


    private static void Refused(EngineError error, string message, Func<object> action) {
        var exception = Assert.Throws<EngineException>(action);
        Assert.Equal(error, exception.Error);
        Assert.Contains(message, exception.Message);
    }


    private static CallDecision Next(IBiddingEngine engine, string hand, string calls) => engine.NextCall(Recorded.Hand(hand), Recorded.Auction(calls));

    private IBiddingEngine Engine(BidNode[] openings) => _host.CreateEngine(Load(openings, []));

    private IBiddingSystem Load(BidNode[] openings, BidNode[] defences) => _host.LoadSystem(BiddingSystemJson.DumpSystem(Document(openings, defences)));

    private static BiddingSystem Document(BidNode[] openings, BidNode[] defences) {
        return new BiddingSystem { SystemName = "Test", Roots = [new Root { Name = "Otwarcia", Bids = [.. openings] }, new Root { Name = "Obrona", Bids = [.. defences] }] };
    }


    private static BidNode Bid(string text, string condition, Action<BidNode>? with = null) {
        var call = Recorded.Call(text);
        var node = new BidNode { Type = call.Type, Color = call.Color, Value = call.Level, Condition = condition };
        with?.Invoke(node);
        return node;
    }


    private static Bid Plain(string text) {
        var call = Recorded.Call(text);
        return new Bid { Type = call.Type, Color = call.Color, Value = call.Level };
    }
}
