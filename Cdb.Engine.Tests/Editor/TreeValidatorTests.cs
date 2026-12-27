using Model.Bidding.Bids;
using Model.Bidding.Validation;
using static Cdb.EngineTests.TestSystem;

namespace Cdb.EngineTests.Editor;

public class TreeValidatorTests {

    public static TheoryData<string> Seeds => [.. SeedNames];


    /// <summary>A line is <c>path | node id | conventions | message | range repair | text repair</c>.</summary>
    [Theory]
    [MemberData(nameof(Seeds))]
    public void Seeds_have_the_recorded_issues(string name) {
        var issues = new TreeValidator().Validate(Seed(name));

        Assert.All(issues, issue => Assert.Equal(ValidationSeverity.Error, issue.Severity));
        Snapshot.Matches($"{name} issues", [.. issues.Select(issue =>
            $"{issue.Path} | {issue.NodeId} | {issue.ConventionContext} | {issue.Message} | {Write(issue.Repair)} | {issue.ConditionRepair}")]);
    }


    [Fact]
    public void Sound_tree_has_no_issues() {
        Assert.Empty(Validate(Node("1H", "12-17", h: "5+", next: Node("2H", "6-9", h: "3+", next: Node("4H", "16-17")))));
    }


    [Fact]
    public void Partners_have_to_alternate() {
        var system = Build([Node("1H", next: Node("2H"))]);
        system.Openings().Bids[0].NextBids[0].OpenerBid = true;

        var issue = Assert.Single(new TreeValidator().Validate(system));
        Assert.Equal("Nieprawidłowa kolejność graczy: odzywka należy do tego samego gracza co jej rodzic.", issue.Message);
        Assert.Equal("Otwarcia > 1♥ > 2♥", issue.Path);
    }


    [Fact]
    public void Range_upside_down_is_reported_and_also_cannot_be_met() {
        Assert.Equal([
            "Zakres punktów: dolny limit (15) jest większy od górnego (12).",
            "Odzywka niemożliwa przez ograniczenia punktowe (otwierający). Warunek: 15-12, dotychczas: 0-40."
        ], Validate(Node("1C", "15-12")));
    }


    [Fact]
    public void Bounds_outside_the_domain_are_reported_one_by_one() {
        Assert.Equal([
            "Zakres punktów: górny limit (41) jest poza dopuszczalnym przedziałem [0, 40].",
            "Układ trefli: górny limit (14) jest poza dopuszczalnym przedziałem [0, 13].",
            "Układ pików: dolny limit (14) jest poza dopuszczalnym przedziałem [0, 13].",
            "Odzywka niemożliwa przez długość koloru (otwierający), piki. Warunek: 14+, dotychczas: 0-13."
        ], Validate(Node("1C", "12-41", s: "14+", c: "3-14")));
    }


    [Fact]
    public void Later_bid_cannot_contradict_an_earlier_one_of_the_same_player() {
        Assert.Equal(["Odzywka niemożliwa przez ograniczenia punktowe (otwierający). Warunek: 15+, dotychczas: 12-14."],
            Validate(Node("1C", "12-14", next: Node("1D", "15+", next: Node("1H", "15+", next: Node("1S", "50+"))))));

        Assert.Equal(["Odzywka niemożliwa przez długość koloru (odpowiadający), kiery. Warunek: 4+, dotychczas: 0-3."],
            Validate(Node("1C", next: Node("1D", h: "-3", next: Node("1S", next: Node("2H", h: "4+"))))));
    }


    [Fact]
    public void Hand_has_thirteen_cards() {
        Assert.Equal(["Ręka niemożliwa (otwierający): minimalne długości kolorów sumują się do 14, a ręka ma 13 kart. trefle 0-13, kara 0-13, kiery 7-13, piki 7-13."],
            Validate(Node("1C", s: "7+", next: Node("1D", next: Node("1H", h: "7+")))));
    }


    [Fact]
    public void Pair_has_forty_points_and_thirteen_cards_in_a_suit() {
        Assert.Equal(["Punkty pary niemożliwe: minimalna suma 41 przekracza 40. Otwierający 21-40, odpowiadający 20-40."],
            Validate(Node("1C", "21+", next: Node("1D", "20+"))));

        Assert.Equal(["Długość koloru piki u pary niemożliwa: minimalna suma 14 przekracza 13. Otwierający 7-13, odpowiadający 7-13."],
            Validate(Node("1S", s: "7+", next: Node("2S", s: "7+"))));
    }


    [Fact]
    public void Broken_branch_is_not_followed_but_its_siblings_are() {
        var issues = Issues(Node("1C", "12-14", next: [
            Node("1D", "41+", next: Node("1H", "60+")),
            Node("1S", next: Node("2S", "15+"))
        ]));

        Assert.Equal(["Otwarcia > 1♣ > 1♦", "Otwarcia > 1♣ > 1♠ > 2♠"], issues.Select(issue => issue.Path).Distinct());
    }


    [Theory]
    [InlineData("12-14 PC, układ", 12, 14)]
    [InlineData("układ, 12 – 14 pc", 12, 14)]
    [InlineData("12—14 PC", 12, 14)]
    [InlineData("Poniżej 9 PC", null, 9)]
    [InlineData("powyżej 8 PC", 8, null)]
    [InlineData("10+ PC", 10, null)]
    public void Points_in_the_text_that_the_ranges_lack_come_with_a_range_repair(string text, int? lower, int? upper) {
        var repairs = Issues(Told("1C", text)).Select(issue => issue.Repair).ToList();
        var expected = new List<RangeRepair>();

        if (lower != null) {
            expected.Add(new RangeRepair("pointsRange", "lower", lower.Value));
        }

        if (upper != null) {
            expected.Add(new RangeRepair("pointsRange", "upper", upper.Value));
        }

        Assert.Equal(expected, repairs);
    }


    [Theory]
    [InlineData("układ, 10+ PC")]
    [InlineData("układ, poniżej 9 PC")]
    [InlineData("12-14 PCX")]
    [InlineData("forsujące")]
    [InlineData("")]
    public void Text_without_recognisable_points_is_left_alone(string text) {
        Assert.Empty(Issues(Told("1C", text)));
    }


    [Fact]
    public void Text_looser_than_the_auction_is_rewritten_around_the_points() {
        var issues = Issues(Node("1C", "12-14", with: node => node.Condition = null, next: Node("1D", next: Told("1H", "Ładne 10-14 PC, i co z tego"))));

        var issue = Assert.Single(issues);
        Assert.Equal("Znaczenie podaje dolny limit 10 PC, ale z dotychczasowej licytacji wynika 12-14.", issue.Message);
        Assert.Null(issue.Repair);
        Assert.Equal("Ładne 12-14 PC, i co z tego", issue.ConditionRepair);
    }


    [Fact]
    public void Text_that_agrees_with_earlier_bids_needs_no_range_of_its_own() {
        Assert.Empty(Issues(Node("1S", "12-14", s: "5+", with: node => node.Condition = null, next: Node("2C", next: Told("2S", "12-14 PC, 5+ pików")))));
    }


    [Theory]
    [InlineData("5+ kierów", "heartsCardRange lower 5")]
    [InlineData("5 + KIERÓW", "heartsCardRange lower 5")]
    [InlineData("brak 4 pików", "spadesCardRange upper 3")]
    [InlineData("dokładnie 3 trefle", "clubsCardRange lower 3, clubsCardRange upper 3")]
    [InlineData("dokladnie 0 kar", "diamondsCardRange upper 0")]
    [InlineData("4+ kar, brak 6 kar", "diamondsCardRange lower 4, diamondsCardRange upper 5")]
    [InlineData("4+ kartowy fit", "")]
    [InlineData("brak 4 kart", "")]
    [InlineData("kiery 5+", "")]
    public void Suit_lengths_in_the_text_come_with_a_range_repair(string text, string expected) {
        Assert.Equal(expected, string.Join(", ", Issues(Told("1C", text)).Select(issue => Write(issue.Repair))));
    }


    [Fact]
    public void Suit_length_looser_than_the_ranges_is_true_and_stays_silent() {
        Assert.Empty(Issues(Node("1S", s: "6+", with: node => node.Condition = "5+ pików")));
    }


    [Fact]
    public void Issue_names_the_conventions_on_the_way_and_the_node() {
        var broken = Node("2H", "50+", with: node => (node.Condition, node.Convention) = (null, " Transfer "));
        var issues = Issues(Node("1NT", with: node => (node.Condition, node.Convention) = (null, "Słabe BA"), next: Node("X", next: broken)));

        Assert.All(issues, issue => {
            Assert.Equal("1NT: Słabe BA | 2♥: Transfer", issue.ConventionContext);
            Assert.Equal("Otwarcia > 1NT > X > 2♥", issue.Path);
            Assert.Equal(broken.NodeId, issue.NodeId);
        });
    }


    [Fact]
    public void Every_root_is_checked_with_disabled_bids_and_an_unnamed_root_has_a_stand_in() {
        var system = Build([Node("1C", "50+", with: node => node.IsDisabled = true)], Node("1D", "50+"));
        system.Roots.Add(new Root { Bids = [Node("1H", "50+")] });

        Assert.Equal(["Otwarcia > 1♣", "Obrona > 1♦", "<root> > 1♥"], new TreeValidator().Validate(system).Select(issue => issue.Path).Distinct());
    }


    /// <summary>A bid that says something in words and nothing in its ranges.</summary>
    private static BidNode Told(string call, string text) => Node(call, with: node => node.Condition = text);

    private static List<ValidationIssue> Issues(BidNode opening) => new TreeValidator().Validate(Build([opening]));

    private static string[] Validate(BidNode opening) => [.. Issues(opening).Select(issue => issue.Message)];

    private static string Write(RangeRepair? repair) => repair == null ? "" : $"{repair.Field} {repair.Bound} {repair.Value}";
}
