using System.IO.Compression;
using Cdb.Engine;
using Cdb.Engine.Documents;
using Cdb.Server.Contracts;
using Cdb.Server.Services;

namespace Cdb.Server.Tests;

public sealed class SystemDigestTests {

    [Fact]
    public void Shows_every_variant_of_an_opening() {
        var digest = Digest("WJ Jassem");

        Assert.Equal("Trefl wieloznaczny, starsze od pięciu kart, silne 1NT, słabe dwukolorówki", digest.Summary);
        Assert.Equal(["1Clubs", "1Diamonds", "1Hearts 1Spades", "1NoTrump"], digest.Openings.Select(Calls));
        Assert.Equal(
            ["12-14 PC, zrówn. / 12-17 PC, 5+ trefli / 18+ PC", "12-14 PC, układ 4441 / 12-17 PC, 5+ karo", "12-17 PC, 5+ kart", "15-17 PC, zrówn."],
            digest.Openings.Select(Meanings));
        Assert.Equal(
            ["7-11 PC, układ 4-5 na starszych", "7-11 PC, 6 kierów lub pików", "7-11 PC, 5+ kart i 5+ w młodszym", "7-11 PC, 5-5 na młodszych"],
            Section(digest, "Otwarcia na wysokości dwóch").Cards.Select(Meanings));
        Assert.Equal(
            ["12-21 PC, 5+ trefli / 12-14 PC, zrówn.", "12-21 PC, 5+ kart", "15-17 PC, zrówn."],
            Digest("Naturalny").Openings.Select(Meanings));
    }


    /// <summary>Hands are written as points:spades:hearts:diamonds:clubs.</summary>
    [Theory]
    [InlineData("15-17 PC, zrówn.", "15-17:2-5:2-5:2-5:2-5")]
    [InlineData("15-17 PC, zrówn., 4 piki", "15-17:4-4:2-4:2-5:2-5")]
    [InlineData("układ 4333", ":4-4:3-3:3-3:")]
    [InlineData("układ 5-5 na starszych", ":5-5:5-5::")]
    [InlineData("5 pików i 4 kiery", ":5-5:4-4::")]
    [InlineData("5+ kierów i 5+ trefli", "::5-::5-")]
    [InlineData("4-6 pików", ":4-6:::")]
    [InlineData("16+ PC, 3+ karo", "16-:::3-:")]
    [InlineData("11-15 PC, trójkolorowa, krótkość w karach", "11-15:4-:4-:0-1:4-")]
    [InlineData("11-15 PC, bez starszej piątki", "11-15:-4:-4::")]
    [InlineData("4+ trefli", ":-3:-3:-3:")]
    [InlineData("8+ PC, bez starszej czwórki", "8-:-3:-3::")]
    [InlineData("13-14 PC, zrówn., bez starszej czwórki / 15-17 PC, zrówn.", "13-14:2-3:2-3:2-5:2-5", "15-17:2-4:2-4:2-5:2-5")]
    [InlineData("układ 4405, 4414 lub 4315", ":4-4:4-4:0-0:5-5", ":4-4:4-4:1-1:4-4", ":4-4:3-3:1-1:5-5")]
    [InlineData("dowolna trójkolorowa", ":-1:4-:4-:4-", ":4-:-1:4-:4-", ":4-:4-:-1:4-", ":4-:4-:4-:-1")]
    [InlineData("trójkolorowa, krótkość w treflach lub karach", ":4-:4-:-1:4-", ":4-:4-:4-:-1")]
    [InlineData("8 PC", "8-8::::")]
    [InlineData("12-19 PC, zrówn.", "12-14:2-4:2-4:2-5:2-5", "15-19:2-4:2-4:2-5:2-5")]
    [InlineData("12-14 PC, zrówn. / 18-19 PC, zrówn.", "12-14:2-4:2-4:2-5:2-5", "18-19:2-4:2-4:2-5:2-5")]
    [InlineData("12+ PC", "12-::::", "15-:5-:::")]
    [InlineData("dowolny układ 4441", ":4-4:4-4:4-4:1-1", ":4-4:4-4:1-1:4-4", ":4-4:1-1:4-4:4-4", ":1-1:4-4:4-4:4-4")]
    [InlineData("układ 4441 lub 4414", ":4-4:4-4:4-4:1-1", ":4-4:4-4:1-1:4-4")]
    [InlineData("5-4 na starszych", ":5-:4-::", ":4-:5-::")]
    [InlineData("5-5, w tym starszy", ":5-:5-::", ":5-::5-:", ":5-:::5-", "::5-:5-:", "::5-::5-")]
    [InlineData("dowolne 5-5", ":5-:5-::", ":5-::5-:", ":5-:::5-", "::5-:5-:", "::5-::5-", ":::5-:5-")]
    [InlineData("5+ pików i 5+ w innym kolorze", ":5-:5-::", ":5-::5-:", ":5-:::5-")]
    [InlineData("7+ trefli lub karo", ":::7-:", "::::7-")]
    [InlineData("7+ kart w dowolnym kolorze", ":7-:::", "::7-::", ":::7-:", "::::7-")]
    [InlineData("", "::::")]
    public void Puts_ranges_into_words(string words, params string[] hands) {
        Assert.Equal(words, string.Join(" / ", HandWords.Describe(hands.Select(Hand), BidColor.Diamonds)));
    }


    [Fact]
    public void Puts_calls_that_mean_the_same_on_one_card() {
        var three = Section(Digest("WJ Jassem"), "Otwarcia na wysokości trzech").Cards;

        Assert.Equal(["3Clubs 3Diamonds 3Hearts 3Spades", "3NoTrump"], three.Select(Calls));
        Assert.Equal(["0-11 PC, 7+ kart"], three[0].Meanings);
        Assert.Equal("Gambling - 3 BA", three[1].Title);
        Assert.Equal("9-14 PC, 7+ trefli lub karo", Meanings(three[1]));
        Assert.Equal(["1Clubs", "1Diamonds 1Hearts 1Spades", "1NoTrump"], Digest("Naturalny").Openings.Select(Calls));
    }


    /// <summary>Hands are written as points:spades:hearts:diamonds:clubs.</summary>
    [Theory]
    [InlineData("4 karty i 5+ trefli", BidColor.Hearts, "::4-4::5-")]
    [InlineData("5+ kart i 5+ w innym kolorze", BidColor.Hearts, ":5-:5-::", "::5-:5-:", "::5-::5-")]
    [InlineData("4+ kart i 5+ w starszym", BidColor.Clubs, ":5-:::4-", "::5-::4-")]
    [InlineData("zrówn., 4 karty", BidColor.Spades, ":4-4:2-4:2-5:2-5")]
    [InlineData("6 kierów lub pików", BidColor.Hearts, ":6-6:::", "::6-6::")]
    [InlineData("5-5 na młodszych", BidColor.Clubs, ":::5-:5-")]
    public void Leaves_out_the_name_of_the_suit(string words, BidColor color, params string[] hands) {
        Assert.Equal(words, string.Join(" / ", HandWords.Describe(hands.Select(Hand), color, anySuit: true)));
    }


    [Fact]
    public void Lists_every_convention_once() {
        var digest = Digest("WJ Jassem");
        var doubles = Section(digest, "Kontry").Tags;
        var conventions = Section(digest, "Konwencje").Tags;

        Assert.Contains("Kontra wywoławcza", doubles);
        Assert.Contains("Blackwood", conventions);
        Assert.Single(conventions, name => name.StartsWith("cue", StringComparison.OrdinalIgnoreCase));
        Assert.Empty(conventions.Intersect(doubles));
        Assert.DoesNotContain("Precision", conventions);
        Assert.DoesNotContain("Off-System", conventions);
    }


    [Fact]
    public void Shows_a_pass_only_when_it_means_something() {
        var pass = new BidNode { Type = BidType.Pass, PointsRange = Range("13-"), Convention = "Silny pas" };

        var card = Assert.Single(Digest(new Root { Name = "Otwarcia", Bids = [pass] }).Openings);
        Assert.Equal((BidType.Pass, "Silny pas", "13+ PC"), (card.Calls[0].Type, card.Title, card.Meanings[0]));

        pass.PointsRange = null;
        pass.Convention = null;
        Assert.Empty(Digest(new Root { Name = "Otwarcia", Bids = [pass] }).Openings);
    }


    [Fact]
    public void Leaves_out_what_is_switched_off() {
        var stayman = new BidNode { Type = BidType.Submit, Color = BidColor.Clubs, Value = 2, Convention = "Stayman" };
        var opening = new BidNode { Type = BidType.Submit, Color = BidColor.NoTrump, Value = 1, PointsRange = Range("15-17"), IsDisabled = true, NextBids = [stayman] };

        var digest = Digest(new Root { Name = "Otwarcia", Bids = [opening] });
        Assert.Empty(digest.Openings);
        Assert.Empty(digest.Sections);
    }


    [Fact]
    public void Carries_the_agreements_of_the_author() {
        var system = new BiddingSystem { Details = new SystemDetails { Responses = "Czwarty kolor: forsuje\n\n2/1 do końcówki", Leads = "odmienny", Discards = " " } };
        var digest = SystemDigestBuilder.Build(Guid.Empty, system);

        Assert.Equal([("Czwarty kolor", "forsuje"), (null, "2/1 do końcówki")], Section(digest, "Odpowiedzi").Cards.Select(card => (card.Title, card.Meanings[0])));
        Assert.Equal([("Wist", "odmienny")], Section(digest, "Wist i zrzutki").Cards.Select(card => (card.Title, card.Meanings[0])));
    }


    private static string Calls(DigestCard card) => string.Join(' ', card.Calls.Select(call => $"{call.Value}{call.Color}"));


    private static string Meanings(DigestCard card) => string.Join(" / ", card.Meanings);


    private static BidNode Hand(string text) {
        var ranges = text.Split(':').Select(Range).ToList();
        return new BidNode {
            Condition = "nie czytaj tego",
            Description = "tego też nie",
            PointsRange = ranges[0],
            SpadesCardRange = ranges[1],
            HeartsCardRange = ranges[2],
            DiamondsCardRange = ranges[3],
            ClubsCardRange = ranges[4]
        };
    }


    private static NumberRange? Range(string text) {
        static int? Number(string number) => number == "" ? null : int.Parse(number);
        return text.Split('-') is [var lower, var upper] ? new NumberRange { Lower = Number(lower), Upper = Number(upper) } : null;
    }


    private static DigestSection Section(SystemDigest digest, string title) => Assert.Single(digest.Sections, section => section.Title == title);


    private static SystemDigest Digest(params Root[] roots) => SystemDigestBuilder.Build(Guid.Empty, new BiddingSystem { Roots = [.. roots] });


    private static SystemDigest Digest(string name) {
        using var reader = new StreamReader(new GZipStream(typeof(SystemDigestTests).Assembly.GetManifestResourceStream($"{name}.json.gz")!, CompressionMode.Decompress));
        return SystemDigestBuilder.Build(Guid.Empty, BiddingSystemJson.LoadSystem(reader.ReadToEnd())!);
    }
}
