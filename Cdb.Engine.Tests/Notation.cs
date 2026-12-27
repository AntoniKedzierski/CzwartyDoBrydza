using Model;
using Model.Bidding;
using Model.Bidding.Bids;
using Model.Enums;

namespace Cdb.EngineTests;

/// <summary>Short text for hands (<c>AKQ32.K54.762.J8</c>, spades first), calls (<c>1H 2NT p X XX</c>) and ranges.</summary>
public static class Notation {

    private const string Ranks = "23456789TJQKA";
    private static readonly string[] Strains = ["", "C", "D", "H", "S", "NT"];


    public static Hand Hand(string text) {
        var suits = text.Split('.');
        var cards = suits
            .SelectMany((suit, index) => suit.Select(rank => new Card((CardValue)Ranks.IndexOf(rank), (CardColor)(3 - index))))
            .ToList();

        Assert.Equal(4, suits.Length);
        Assert.Equal(13, cards.Select(card => (card.Value, card.Color)).Distinct().Count());
        return new Hand(cards);
    }


    public static string Write(Hand hand) {
        return string.Join('.', new[] { CardColor.Spades, CardColor.Hearts, CardColor.Diamonds, CardColor.Clubs }
            .Select(color => string.Concat(hand.OfColor(color).Select(card => Ranks[(int)card.Value]))));
    }


    public static Bid Call(string text) {
        return text switch {
            "p" => new Bid { Type = BidType.Pass },
            "X" => new Bid { Type = BidType.Double },
            "XX" => new Bid { Type = BidType.Redouble },
            _ => new Bid { Type = BidType.Submit, Value = text[0] - '0', Color = (BidColor)Array.IndexOf(Strains, text[1..]) }
        };
    }


    public static string Write(Bid bid) {
        return bid.Type switch {
            BidType.Pass => "p",
            BidType.Double => "X",
            BidType.Redouble => "XX",
            _ => $"{bid.Value}{Strains[(int)bid.Color]}"
        };
    }


    public static string[] Calls(string text) => text.Split(' ', StringSplitOptions.RemoveEmptyEntries);


    public static Auction Auction(string calls, PlayerPosition dealer = PlayerPosition.North) {
        var auction = new Auction();
        auction.Start(dealer);

        foreach (var call in Calls(calls)) {
            auction.Submit(Call(call));
        }

        return auction;
    }


    /// <summary><c>12-14</c>, <c>5+</c>, <c>-9</c> (at most nine) or <c>4</c>.</summary>
    public static NumberRange? Range(string? text) {
        if (text == null) {
            return null;
        }

        if (text.EndsWith('+')) {
            return new NumberRange(int.Parse(text[..^1]), null);
        }

        if (text.StartsWith('-')) {
            return new NumberRange(null, int.Parse(text[1..]));
        }

        var bounds = text.Split('-').Select(int.Parse).ToArray();
        return new NumberRange(bounds[0], bounds[^1]);
    }
}
