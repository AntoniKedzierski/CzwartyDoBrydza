using System.Text.Json.Serialization;

namespace Model.Bidding.Generator;

[JsonConverter(typeof(JsonStringEnumConverter<RuleSection>))]
public enum RuleSection {
    Opening,
    Response,
    Defence,
    InterjectedResponse
}


[JsonConverter(typeof(JsonStringEnumConverter<RuleBidKind>))]
public enum RuleBidKind {
    Suit,
    NoTrump,
    Raise,
    Double,
    Redouble
}


[JsonConverter(typeof(JsonStringEnumConverter<SuitSet>))]
public enum SuitSet {
    Any,
    Majors,
    Minors,
    Clubs,
    Diamonds,
    Hearts,
    Spades
}


/// <summary>
/// Wzorzec odzywki. Kolor bez skoku stoi na najniższym możliwym poziomie, ze skokiem - wyżej (bez poziomu o jeden). Podniesienie
/// bez poziomu to końcówka w kolorze partnera. Kolory partnera i przeciwnika nie są nowym kolorem, więc kolor ich nie obejmuje.
/// </summary>
public class RuleBid {

    public RuleBidKind Kind { get; set; }

    public int? Level { get; set; }

    public SuitSet Suits { get; set; }

    public bool Jump { get; set; }
}


/// <summary>
/// Jedna reguła generatora. Rozwija się na tyle odzywek drzewa, ile kolorów i sytuacji obejmuje jej wzorzec.
/// </summary>
public class SystemRule {

    public Guid RuleId { get; set; } = Guid.NewGuid();

    public RuleSection Section { get; set; }

    /// <summary>0 przed wszystkim, wyższa liczba później.</summary>
    public int Priority { get; set; }

    /// <summary>Odzywka, na którą reguła odpowiada: partnera w odpowiedziach, przeciwnika w obronie. Pusta przy otwarciach.</summary>
    public RuleBid? After { get; set; }

    /// <summary>Odpowiedź na wejście partnera w obronie, a nie na jego otwarcie.</summary>
    public bool AfterDefence { get; set; }

    /// <summary>Wtrącenie przeciwnika - tylko w odpowiedziach po wtrąceniu.</summary>
    public RuleBid? Interjection { get; set; }

    public RuleBid Bid { get; set; } = new();

    public NumberRange? PointsRange { get; set; }

    public NumberRange? BidSuitRange { get; set; }

    public NumberRange? PartnerSuitRange { get; set; }

    public NumberRange? OpponentSuitRange { get; set; }

    /// <summary>Każdy kolor, którego nie opisuje żaden z zakresów wyżej.</summary>
    public NumberRange? OtherSuitsRange { get; set; }

    public decimal? OpponentStops { get; set; }

    /// <summary>Przy kilku pasujących kolorach wybierany jest wyższy, a nie najniższy.</summary>
    public bool HigherFirst { get; set; }

    public bool OneRoundForcing { get; set; }

    public bool GameForcing { get; set; }

    public bool SignOff { get; set; }

    /// <summary>Odzywka ustala kolor gry, dalej licytacja z bilansu prowadzi do końcówki w nim.</summary>
    public bool SettlesColor { get; set; }

    /// <summary>Znaczenie odzywki. Puste - składane z warunków. <c>{kolor}</c> zastępowany jest nazwą koloru odzywki.</summary>
    public string? Condition { get; set; }
}
