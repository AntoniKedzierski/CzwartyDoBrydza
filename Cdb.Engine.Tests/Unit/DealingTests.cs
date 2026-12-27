using Model;
using Model.Dealing;
using Model.Enums;

namespace Cdb.EngineTests.Unit;

/// <summary>Expected numbers and cards come from the web client's <c>deals.ts</c>, which has to deal the same boards.</summary>
public class DealingTests {

    [Theory]
    [InlineData("test", 2949673445u, new[] { 3079946387u, 1488242721u, 1149230787u, 1078269322u, 3765337915u })]
    [InlineData("Łódź-42", 4184220056u, new[] { 525293879u, 1709248319u, 4203151308u, 1911107704u, 2168900345u })]
    public void Random_sequence_matches_the_clients(string seed, uint hash, uint[] expected) {
        var random = DealRandom.FromSeed(seed);

        Assert.Equal(hash, DealRandom.Hash(seed));
        Assert.Equal(expected, expected.Select(_ => (uint)(random.NextDouble() * 4294967296.0)));
    }


    [Theory]
    [InlineData("test", 0, PlayerPosition.North, "KJT94.T85.K93.72 Q76.A32.Q875.Q83 832.QJ97.T4.JT54 A5.K64.AJ62.AK96")]
    [InlineData("test", 1, PlayerPosition.East, "QJ53.K854.T87.63 K9.JT9.A96.J8752 T64.Q632.J42.K94 A872.A7.KQ53.AQT")]
    [InlineData("Łódź-42", 0, PlayerPosition.North, "KT964.J5.64.AK63 32.AQ94.J85.9742 8.KT8632.A73.JT5 AQJ75.7.KQT92.Q8")]
    [InlineData("Łódź-42", 1, PlayerPosition.East, "Q87.QJT74.KJ65.4 AJ964.K832.Q93.T T3.9.A742.Q98752 K52.A65.T8.AKJ63")]
    public void Boards_match_the_clients(string seed, int index, PlayerPosition dealer, string hands) {
        var deal = DealGenerator.Generate(index + 1, seed)[index];

        Assert.Equal(dealer, deal.Dealer);
        Assert.Equal(hands, string.Join(' ', Enum.GetValues<PlayerPosition>().Select(seat => Notation.Write(deal.Hands[seat]))));
    }


    [Fact]
    public void Deal_of_a_session_is_rebuilt_on_its_own() {
        Assert.Equal(DealRandom.ForDeal("test", 7).NextDouble(), DealRandom.ForDeal("  test ", 7).NextDouble());
        Assert.NotEqual(DealRandom.ForDeal("test", 7).NextDouble(), DealRandom.ForDeal("test", 8).NextDouble());
    }


    [Fact]
    public void Validate_accepts_a_deal_and_names_what_is_wrong_with_a_broken_one() {
        var hands = DealGenerator.Generate(1, "test")[0].Hands
            .Select(entry => (entry.Key, (IReadOnlyCollection<Card>)entry.Value.Cards))
            .ToList();

        Assert.Null(DealGenerator.Validate(hands));
        Assert.Contains("four hands", DealGenerator.Validate(hands[..3]));
        Assert.Contains("thirteen", DealGenerator.Validate([.. hands[..3], (hands[3].Key, [.. hands[3].Item2.Skip(1)])]));
        Assert.Contains("more than once", DealGenerator.Validate([.. hands[..3], (hands[3].Key, hands[0].Item2)]));
    }


    [Fact]
    public void Practice_deal_gives_the_seat_a_hand_for_the_bid() {
        var target = TestSystem.Node("1S", "12-14", s: "5+", h: "-3");

        for (var index = 0; index < 50; index++) {
            var hands = PracticeDealer.Deal(DealRandom.ForDeal("practice", index), target, PlayerPosition.South)!;

            Assert.True(target.Matches(hands[PlayerPosition.South]));
            Assert.Null(DealGenerator.Validate([.. hands.Select(entry => (entry.Key, (IReadOnlyCollection<Card>)entry.Value.Cards))]));
        }
    }


    [Fact]
    public void Practice_deal_gives_up_on_a_bid_nobody_can_hold() {
        Assert.Null(PracticeDealer.Deal(DealRandom.FromSeed("x"), TestSystem.Node("1S", s: "7+", h: "7+"), PlayerPosition.North));
    }
}
