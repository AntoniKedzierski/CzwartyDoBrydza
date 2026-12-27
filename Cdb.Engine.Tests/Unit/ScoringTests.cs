using Model.Enums;
using Model.Scoring;

namespace Cdb.EngineTests.Unit;

public class ScoringTests {

    [Theory]
    [InlineData("1C", 7, 70, 70)]
    [InlineData("1NT", 7, 90, 90)]
    [InlineData("2S", 9, 140, 140)]
    [InlineData("3NT", 9, 400, 600)]
    [InlineData("3NT", 11, 460, 660)]
    [InlineData("4S", 10, 420, 620)]
    [InlineData("5C", 11, 400, 600)]
    [InlineData("6NT", 12, 990, 1440)]
    [InlineData("6D", 12, 920, 1370)]
    [InlineData("7S", 13, 1510, 2210)]
    [InlineData("4S", 8, -100, -200)]
    public void Undoubled(string contract, int tricks, int expected, int vulnerable) {
        Check(contract, tricks, Doubling.None, expected, vulnerable);
    }


    [Theory]
    [InlineData("1NT", 7, 180, 180)]
    [InlineData("2S", 8, 470, 670)]
    [InlineData("4S", 11, 690, 990)]
    [InlineData("4S", 9, -100, -200)]
    [InlineData("4S", 8, -300, -500)]
    [InlineData("4S", 7, -500, -800)]
    [InlineData("4S", 6, -800, -1100)]
    public void Doubled(string contract, int tricks, int expected, int vulnerable) {
        Check(contract, tricks, Doubling.Doubled, expected, vulnerable);
    }


    [Theory]
    [InlineData("1NT", 7, 560, 760)]
    [InlineData("2S", 9, 840, 1240)]
    [InlineData("4S", 8, -600, -1000)]
    public void Redoubled(string contract, int tricks, int expected, int vulnerable) {
        Check(contract, tricks, Doubling.Redoubled, expected, vulnerable);
    }


    private static void Check(string contract, int tricks, Doubling doubling, int expected, int vulnerable) {
        var bid = Notation.Call(contract);

        Assert.Equal(expected, BridgeScoring.Score(bid.Value!.Value, bid.Color, tricks, false, doubling));
        Assert.Equal(vulnerable, BridgeScoring.Score(bid.Value!.Value, bid.Color, tricks, true, doubling));
    }
}
