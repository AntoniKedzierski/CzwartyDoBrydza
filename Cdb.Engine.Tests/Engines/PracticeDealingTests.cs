using Cdb.Engine;
using Model.Bidding.AI;
using Model.Bidding.Bids;
using Model.Dealing;
using static Cdb.EngineTests.TestSystem;
using Domain = Model.Enums;

namespace Cdb.EngineTests.Engines;

/// <summary>The expected deals are dealt the way the server deals them today, so the seeds of the players keep their deals.</summary>
public abstract class PracticeDealingTests(Func<SolverOptions, IEngineHost> open) : IDisposable {

    private readonly IEngineHost _host = open(new SolverOptions { Enabled = false });
    private readonly BiddingSystem _model = Seed("WJ Jassem");
    private IBiddingEngine? _loaded;

    private IBiddingEngine Engine => _loaded ??= _host.CreateEngine(_host.LoadSystem(SeedJson("WJ Jassem")));


    public void Dispose() => _host.Dispose();


    [Theory]
    [InlineData(PracticeRole.Opener, Domain.PlayerPosition.South)]
    [InlineData(PracticeRole.Responder, Domain.PlayerPosition.North)]
    public void Solo_opening(PracticeRole role, Domain.PlayerPosition opener) {
        var opening = Opening("1NT");

        for (var index = 0; index < 8; index++) {
            var hands = PracticeDealer.Deal(DealRandom.ForDeal("solo", index), opening, opener)!;
            var deal = Engine.DealForPractice(new PracticeRequest { Seed = "solo", Index = index, Role = role, OpeningId = opening.NodeId })!;

            Assert.Equal(new PracticeDeal(hands.ToContract((Domain.PlayerPosition)(index % 4)), PlayerPosition.South), deal);
            Assert.True(opening.Matches(deal.Deal[(PlayerPosition)opener].ToModel()));
        }
    }


    [Fact]
    public void Nothing_chosen_deals_at_random() {
        var hands = PracticeDealer.Deal(DealRandom.ForDeal("solo", 5), null, Domain.PlayerPosition.South)!;
        Assert.Equal(hands.ToContract(Domain.PlayerPosition.East), Engine.DealForPractice(new PracticeRequest { Seed = "solo", Index = 5 })!.Deal);
    }


    [Fact]
    public void Pair_draws_who_opens_before_the_cards() {
        var opening = Opening("1NT");
        var seats = new[] { Domain.PlayerPosition.South, Domain.PlayerPosition.North };
        var openers = new HashSet<PlayerPosition>();

        for (var index = 0; index < 8; index++) {
            var random = DealRandom.ForDeal("duo", index);
            var opener = seats[random.Next(2)];
            var hands = PracticeDealer.Deal(random, opening, opener)!;

            var deal = Engine.DealForPractice(new PracticeRequest { Seed = "duo", Index = index, Seats = [PlayerPosition.South, PlayerPosition.North], OpeningId = opening.NodeId })!;
            Assert.Equal(new PracticeDeal(hands.ToContract((Domain.PlayerPosition)(index % 4)), (PlayerPosition)opener), deal);
            openers.Add(deal.Seat);
        }

        Assert.Equal(2, openers.Count);
    }


    [Theory]
    [InlineData(PracticeRole.Opener)]
    [InlineData(PracticeRole.Responder)]
    public void Convention_comes_up_in_the_right_seat(PracticeRole role) {
        var convention = _model.AllNodes().Where(node => !string.IsNullOrWhiteSpace(node.Convention)).GroupBy(node => ConventionDealer.Key(node.Convention)).MaxBy(group => group.Count())!.First().Convention!;
        var targets = ConventionDealer.NodesOf(_model, ConventionDealer.Key(convention));
        var found = ConventionDealer.Find(_model, targets, null, null, (Domain.PracticeRole)role, DealRandom.ForDeal("convention", 3))!;

        var deal = Engine.DealForPractice(new PracticeRequest { Seed = "convention", Index = 3, Role = role, Convention = convention })!;
        Assert.Equal(new PracticeDeal(found.Hands.ToContract(found.Dealer), PlayerPosition.South), deal);

        var bidder = role == PracticeRole.Opener ? PlayerPosition.South : PlayerPosition.North;
        Assert.Contains(Seated(deal.Deal), entry => entry.Seat == bidder && entry.Call.Convention != null && ConventionDealer.Key(entry.Call.Convention) == ConventionDealer.Key(convention));
    }


    [Fact]
    public void Defence_is_made_by_the_practising_seat() {
        var defence = _model.Defences()!.Bids.First(node => _model.FindDefence(node.NodeId) != null);
        var deal = Engine.DealForPractice(new PracticeRequest { Seed = "defence", DefenceId = defence.NodeId })!;

        Assert.Contains(Seated(deal.Deal), entry => entry.Seat == PlayerPosition.South && entry.Call.NodeId == defence.NodeId);
    }


    [Fact]
    public void Hand_nobody_can_hold_gives_no_deal() {
        var impossible = Node("1S", s: "7+", h: "7+");
        var engine = _host.CreateEngine(_host.LoadSystem(BiddingSystemJson.DumpSystem(Build([impossible]))));

        Assert.Null(engine.DealForPractice(new PracticeRequest { OpeningId = impossible.NodeId }));
    }


    [Fact]
    public void Requests_the_system_cannot_meet_are_refused() {
        var opening = Opening("1NT").NodeId;

        Refused(new PracticeRequest { OpeningId = Guid.NewGuid() }, "opening");
        Refused(new PracticeRequest { DefenceId = opening }, "defence");
        Refused(new PracticeRequest { Convention = "No such convention" }, "No such convention");
        Refused(new PracticeRequest { Convention = "?!" }, "?!");
        Refused(new PracticeRequest { OpeningId = opening, DefenceId = Guid.NewGuid() }, "cannot be practised in one deal");
        Refused(new PracticeRequest { Seats = [] }, "Nobody");

        void Refused(PracticeRequest request, string reason) {
            var exception = Assert.Throws<EngineException>(() => Engine.DealForPractice(request));
            Assert.Equal(EngineError.InvalidRequest, exception.Error);
            Assert.Contains(reason, exception.Message);
        }
    }


    [Fact]
    public void System_says_what_can_be_practised() {
        var opening = Opening("1NT");
        var system = Engine.System;

        Assert.Equal((opening.Condition, "1NT"), (system.FindOpening(opening.NodeId)!.Condition, system.FindOpening(opening.NodeId)!.Call.ToString()));
        Assert.Null(system.FindDefence(opening.NodeId));
        Assert.Null(system.FindOpening(Guid.NewGuid()));
        Assert.True(system.HasConvention("STAYMAN") == _model.AllNodes().Any(node => ConventionDealer.Key(node.Convention) == "stayman"));
        Assert.False(system.HasConvention(" "));
    }


    [Fact]
    public void Seeded_deals_are_the_ones_of_the_clients() {
        var deals = _host.GenerateDeals(2, "Łódź-42");

        Assert.Equal([PlayerPosition.North, PlayerPosition.East], deals.Select(deal => deal.Dealer));
        Assert.Equal("KT964.J5.64.AK63", Notation.Write(deals[0].North.ToModel()));
        Assert.Equal("K52.A65.T8.AKJ63", Notation.Write(deals[1].West.ToModel()));
    }


    private IEnumerable<(PlayerPosition Seat, CallDecision Call)> Seated(Deal deal) {
        return Engine.BidOut(deal).Calls.Select((call, index) => (new Auction(deal.Dealer).SeatOf(index), call));
    }


    private BidNode Opening(string call) => _model.Openings().Bids.First(node => !node.IsDisabled && Notation.Write(node) == call);
}
