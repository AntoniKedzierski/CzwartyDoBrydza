using System.IO.Compression;

namespace Cdb.Engine.Native.Tests;

/// <summary>The files recorded for the crate, and the short text they are written in: hands as <c>AKQ32.K54.762.J8</c>, calls as <c>1H 2NT p X XX</c>.</summary>
internal static class Recorded {

    private const string Ranks = "23456789TJQKA";

    private static readonly string[] Strains = ["", "C", "D", "H", "S", "NT"];


    public static string Text(string name) {
        using var reader = new StreamReader(Open(name));
        return reader.ReadToEnd().ReplaceLineEndings("\n");
    }


    public static string[] Lines(string name) => Text($"{name}.txt").Split('\n', StringSplitOptions.RemoveEmptyEntries);


    public static string System(string name) {
        using var reader = new StreamReader(new GZipStream(Open($"{name}.json.gz"), CompressionMode.Decompress));
        return reader.ReadToEnd().ReplaceLineEndings("\n");
    }


    public static Hand Hand(string text) {
        return new Hand(text.Split('.').SelectMany((suit, index) => suit.Select(rank => new Card((CardValue)Ranks.IndexOf(rank), (CardColor)(3 - index)))));
    }


    public static string Write(Hand hand) {
        return string.Join('.', new[] { CardColor.Spades, CardColor.Hearts, CardColor.Diamonds, CardColor.Clubs }
            .Select(color => string.Concat(hand.Cards.Where(card => card.Color == color).Select(card => Ranks[(int)card.Value]))));
    }


    public static string Write(Deal deal) => string.Join(' ', Enum.GetValues<PlayerPosition>().Select(seat => Write(deal[seat])));


    /// <summary>North deals.</summary>
    public static Auction Auction(string calls) => new(PlayerPosition.North, calls.Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(Call));


    public static Call Call(string text) => text switch {
        "p" => Engine.Call.Pass,
        "X" => Engine.Call.Double,
        "XX" => Engine.Call.Redouble,
        _ => Engine.Call.Bid(text[0] - '0', (BidColor)Array.IndexOf(Strains, text[1..]))
    };


    public static string Write(Call call) => call.Type switch {
        BidType.Pass => "p",
        BidType.Double => "X",
        BidType.Redouble => "XX",
        _ => $"{call.Level}{Strains[(int)call.Color]}"
    };


    /// <summary>The first letter of a seat or a pair, <c>-</c> for none.</summary>
    public static string Initial<T>(T? value) where T : struct, Enum => value == null ? "-" : value.ToString()![..1];


    private static Stream Open(string name) => typeof(Recorded).Assembly.GetManifestResourceStream(name) ?? throw new FileNotFoundException(name);
}
