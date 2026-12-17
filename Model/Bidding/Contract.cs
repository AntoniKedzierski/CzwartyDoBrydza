using Model.Enums;
using Model.Helpers;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Model.Bidding; 

public class Contract {

    public int Value { get; set; }

    public BidColor Color { get; set; }

    public bool IsDoubled { get; set; }

    public bool IsRedoubled { get; set; }

    public PlayerPosition Player { get; set; }

    public bool Passed { get; set; }


    public string Decribe(Player[] players) {
        var playerHand = players.GetPlayerHand(Player);
        var dummyHand = players.GetPlayerHand(Player.GetPartner());
        var totalPoints = playerHand.PointsNt + dummyHand.PointsNt;
        var distribution = $"{playerHand.SpadesCount}-{playerHand.HeartsCount}-{playerHand.DiamondsCount}-{playerHand.ClubsCount}";
        var dummyDistribution = $"{dummyHand.SpadesCount}-{dummyHand.HeartsCount}-{dummyHand.DiamondsCount}-{dummyHand.ClubsCount}";

        if (Passed) {
            return ToString();
        }

        return ToString() + $" on {totalPoints} PC with {distribution} and dummy {dummyDistribution}";
    }


    /// <summary>The contract as written on a score sheet: <c>4♠ X</c>.</summary>
    public string Label() {
        return $"{Value}{Color.ColorMark()}" + (IsDoubled ? " X" : "") + (IsRedoubled ? " XX" : "");
    }


    /// <summary>
    /// Combined strength of the declaring pair: a no-trump contract is judged on no-trump points, a suit contract on honour
    /// points plus the length of the pair's trump fit.
    /// </summary>
    public (int PairPoints, int? TrumpCount) PairStrength(IReadOnlyDictionary<PlayerPosition, Hand> hands) {
        var declarer = hands[Player];
        var dummy = hands[Player.GetPartner()];

        if (Color == BidColor.NoTrump) {
            return (declarer.PointsNt + dummy.PointsNt, null);
        }

        var trump = Color.ToCardColor();
        return (declarer.Points + dummy.Points, declarer.OfColor(trump).Count() + dummy.OfColor(trump).Count());
    }


    public override string ToString() {
        if (Passed) {
            return "Passed";
        }

        var result = $"{Player} playes {Value}{Color.ColorMark()}";
        if (IsDoubled) {
            result += " (doubled)";
        }

        if (IsRedoubled) {
            result += " (redoubled)";
        }

        return result;
    }
}
