using Model.Bidding.AI.Engine;
using Model.Bidding.AI.Eval;
using Model.Enums;
using Model.Helpers;
using Newtonsoft.Json;
using System.Diagnostics.CodeAnalysis;

namespace Model.Bidding.Bids;

public class BidNode : InterruptedBid, IEquatable<BidNode>, IEqualityComparer<BidNode>, IComparable<BidNode> {

    /// <summary>Stable identity of the node, serialized so clients can address one exact bid even when several share the same path.</summary>
    public Guid NodeId { get; set; } = Guid.NewGuid();

    public string? Description { get; set; }

    public string? Condition { get; set; }

    public string? Convention { get; set; }

    public NumberRange? PointsRange { get; set; }

    public NumberRange? SpadesCardRange { get; set; }

    public NumberRange? HeartsCardRange { get; set; }

    public NumberRange? DiamondsCardRange { get; set; }

    public NumberRange? ClubsCardRange { get; set; }

    public decimal? SpadesStops { get; set; }

    public decimal? HeartsStops { get; set; }

    public decimal? DiamondsStops { get; set; }

    public decimal? ClubsStops { get; set; }

    public string? ColorDistribution { get; set; }

    public int? Aces { get; set; }

    public int? Kings { get; set; }

    /// <summary>
    /// Per-card requirements. A missing card is unconstrained, <see langword="true"/> requires it and
    /// <see langword="false"/> excludes it.
    /// </summary>
    [System.Text.Json.Serialization.JsonConverter(typeof(FigureRequirementsJsonConverter))]
    public Dictionary<Card, bool>? Figures { get; set; }

    public bool OpenerBid { get; set; }

    public bool SignOff { get; set; }

    public bool OneRoundForcing { get; set; }

    public bool GameForcing { get; set; }

    public bool AutomaticResponse { get; set; }

    public bool GoToOpenings { get; set; }

    public bool IsPreferred { get; set; }

    /// <summary>Kolejność wyboru spośród pasujących odzywek: 0 przed wszystkim, wyższa liczba później.</summary>
    public int Priority { get; set; }

    /// <summary>
    /// Dotyczy wysoce sztucznych odzywek, wymagających alertu ze strony partnera.
    /// </summary>
    public bool Alert { get; set; }

    /// <summary>
    /// Takes this bid, and with it everything below it, out of the simulation without deleting it. Children are not marked in
    /// turn: a branch is reached through its parent, so switching the parent off is enough to switch the whole branch off.
    /// </summary>
    public bool IsDisabled { get; set; }

    /// <summary>
    /// Wtrącenia przeciwnika, po których ta odzywka obowiązuje. Pusta lista - odzywka bez wtrącenia.
    /// </summary>
    /// <remarks>
    /// Odziedziczone <see cref="InterruptedBid.Interjection"/> opisuje jedno wtrącenie, które faktycznie padło w licytacji,
    /// więc na węźle systemu pozostaje puste - węzeł opisuje wzorzec, a nie konkretną licytację.
    /// </remarks>
    public List<Bid> Interjections { get; set; } = [];

    public List<BidNode> NextBids { get; set; } = [];

    /// <summary>Back-reference assigned after deserialization. Never serialized, otherwise the tree becomes cyclic.</summary>
    [JsonIgnore, TextJsonIgnore]
    public BidNode? Parent { get; set; }

    public BiddingGoal RealizedGoal { get; set; }

    public string? AiSource { get; set; }

    /// <summary>
    /// Określa, do której gałęzi drzewa przenieść się z dalszą licytacją.
    /// Wskazywać wolno na odzywkę o tej samej wartości i o tym samym <see cref="OpenerBid"/> - otwierający przechodzi
    /// tylko do swoich odzywek, odpowiadający do swoich.
    /// </summary>
    public Guid? ContinuationNodeId { get; set; }

    /// <summary>
    /// Odzywka wskazana przez <see cref="ContinuationNodeId"/>, wiązana po wczytaniu przez <c>BiddingSystem.AssignContinuations</c>.
    /// </summary>
    /// <remarks>
    /// Nigdy nie serializowana - tak samo jak <see cref="Parent"/>. Przejście wskazuje w bok drzewa, więc w JSON-ie
    /// poddrzewo celu pojechałoby drugi raz, a dwa przejścia wskazujące na siebie nawzajem to nieskończona rekurencja.
    /// Po drucie i do bazy jedzie sam identyfikator.
    /// </remarks>
    [JsonIgnore, TextJsonIgnore]
    public BidNode? Continuation { get; set; }

    public BidColor? OutputGameColor { get; set; }

    public BidColor? InputBidColor { get; set; }

    /// <summary>Aspiracje szlemikowe - odzywka szuka kontraktu wyższego niż końcówka.</summary>
    public bool TryPremiumContract { get; set; }

    public int? SlamConventionIndex { get; set; }


    public BidNode() : base() { }


    public int GetDepth() {
        var parent = Parent;
        var i = 0;

        while (parent != null) {
            i++;
            parent = parent.Parent;
        }

        return i;
    }


    public BidNode? GetGrandparent() => Parent?.Parent;


    public List<BidNode> GetNextBids() => (
        Continuation == null
            ? NextBids
            : NextBids.Concat(Continuation.NextBids)
        )
        .Where(e => !e.IsDisabled)
        .ToList();


    public List<BidNode> GetPath() {
        if (Parent == null) {
            return [this];
        }

        return [.. Parent.GetPath(), this];
    }


    public bool Matches(Hand hand) {
        return hand.Matches(PointsRange, SpadesCardRange, HeartsCardRange, DiamondsCardRange, ClubsCardRange, Aces, Kings, Figures)
            && HasStops(hand, CardColor.Spades, SpadesStops)
            && HasStops(hand, CardColor.Hearts, HeartsStops)
            && HasStops(hand, CardColor.Diamonds, DiamondsStops)
            && HasStops(hand, CardColor.Clubs, ClubsStops);
    }


    /// <summary>Zero oznacza brak zatrzymania w kolorze, każda inna wartość - co najmniej tyle zatrzymań.</summary>
    private static bool HasStops(Hand hand, CardColor color, decimal? stops) {
        if (stops == null) {
            return true;
        }

        var count = (decimal)hand.StopCount(color);
        return stops == 0 ? count == 0 : count >= stops;
    }


    public bool MatchesEntirePath(Hand hand) {
        if (GetDepth() <= 1) {
            return true;
        }

        var lastOwnBidCandidate = GetGrandparent();
        while (lastOwnBidCandidate != null) {
            if (!lastOwnBidCandidate.Matches(hand)) {
                return false;
            }
            lastOwnBidCandidate = lastOwnBidCandidate.GetGrandparent();
        }

        return true;
    }


    public bool Matches(Bid bid) => Type == bid.Type && Color == bid.Color && Value == bid.Value;


    public HandEvaluation Evaluate() {
        // Wszystkie odzwyki tego gracza, od góry drzewa.
        var path = GetPath()
            .Where(e => e.OpenerBid == OpenerBid)
            .OrderBy(e => e)
            .ToList();

        var result = new HandEvaluation();

        foreach (var bidNode in path) {
            result.Evaluate(bidNode);
        }

        return result;
    }


    public BidColor? GetDeclaredGameColor() {
        if (OutputGameColor != null) {
            return OutputGameColor;
        }

        var parent = Parent;
        while (parent != null) {
            if (parent.OutputGameColor != null) {
                return parent.OutputGameColor;
            }
            parent = parent.Parent;
        }

        return null;
    }


    #region Submits
    public static BidNode Submit(int value, BidColor color, string explanation) => new() {
        Type = BidType.Submit,
        Value = value,
        Color = color,
        Explanation = explanation,
        IsFromSystem = false
    };


    public static BidNode SubmitOrPass(Auction auction, int value, BidColor color, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);
        if (value > lowestValue) {
            return Pass($"Chęć zgłoszenia {value}{color}, zamieniła się w PASS, gdyż najniższa dostępna wartość to {lowestValue}{color}.");
        }
        return Submit(value, color, explanation);
    }


    public static BidNode SubmitLowest(Auction auction, BidColor color, int limit, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);
        if (lowestValue > limit) {
            return Pass($"Nie można zgłosić {lowestValue}{color}, gdyż limit wynosił {limit}{color}.");
        }
        return Submit(lowestValue, color, explanation);
    }


    public static BidNode SubmitLowest(Auction auction, BidColor color, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);
        return Submit(lowestValue, color, explanation);
    }


    public static BidNode SubmitWithRaise(Auction auction, BidColor color, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);
        return Submit(lowestValue + 1, color, "Podniesienie. " + explanation);
    }


    public static BidNode Submit(int value, CardColor color, string explanation) => Submit(value, color.ToBidColor(), explanation);


    public static BidNode SubmitGame(BidColor color, string explanation) => color switch {
        BidColor.NoTrump => Submit(3, BidColor.NoTrump, "Zgłoszenie gry. " + explanation),
        BidColor.Spades => Submit(4, BidColor.Spades, "Zgłoszenie gry. " + explanation),
        BidColor.Hearts => Submit(4, BidColor.Hearts, "Zgłoszenie gry. " + explanation),
        BidColor.Diamonds => Submit(5, BidColor.Diamonds, "Zgłoszenie gry. " + explanation),
        BidColor.Clubs => Submit(5, BidColor.Clubs, "Zgłoszenie gry. " + explanation),
        _ => throw new Exception("Invalid color.")
    };


    public static BidNode SubmitLowestLegalGameOrDouble(Auction auction, BidColor color, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);

        // Póki co brak kontry.
        return color switch {
            BidColor.NoTrump => Submit(Math.Max(3, lowestValue), BidColor.NoTrump, explanation),
            BidColor.Spades => Submit(Math.Max(4, lowestValue), BidColor.Spades, explanation),
            BidColor.Hearts => Submit(Math.Max(4, lowestValue), BidColor.Hearts, explanation),
            BidColor.Diamonds => Submit(Math.Max(5, lowestValue), BidColor.Diamonds, explanation),
            BidColor.Clubs => Submit(Math.Max(5, lowestValue), BidColor.Clubs, explanation),
            _ => throw new Exception("Invalid color.")
        };
    }


    public static BidNode SubmitGameOrPass(Auction auction, BidColor color, string explanation) {
        var lowestValue = auction.GetLowestLegalValue(color);

        if (color.IsNoTrumpGame()) {
            return lowestValue >= 4 ? Pass(explanation) : Submit(3, BidColor.NoTrump, explanation);
        }

        if (color.IsMajor()) {
            return lowestValue >= 5 ? Pass(explanation) : Submit(4, color, explanation);
        }

        return lowestValue >= 6 ? Pass(explanation) : Submit(5, color, explanation);
    }


    public static new BidNode Pass(string explanation) => new() {
        Type = BidType.Pass,
        Value = null,
        Color = BidColor.NoColor,
        Explanation = explanation,
        IsFromSystem = false
    };


    public static BidNode Double(string explanation) => new() {
        Type = BidType.Double,
        Value = null,
        Color = BidColor.NoColor,
        Explanation = explanation,
        IsFromSystem = false
    };


    public static BidNode Redouble(string explanation) => new() {
        Type = BidType.Redouble,
        Value = null,
        Color = BidColor.NoColor,
        Explanation = explanation,
        IsFromSystem = false
    };
    #endregion


    public Bid ToBid() {
        // Odzwyki spoza systemu mają swoje wyjaśnienie.
        if (!IsFromSystem) {
            return new("Spoza systemu. " + Explanation) {
                Type = Type,
                Color = Color,
                Value = Value,
                IsFromSystem = IsFromSystem
            };
        }

        return new(Condition ?? "Brak warunku dla systemowej odzywki.") {
            Type = Type,
            Color = Color,
            Value = Value,
            IsFromSystem = IsFromSystem
        };
    }


    public void AssignParent(BidNode? parent) {
        Parent = parent;
        foreach (var child in NextBids) {
            child.AssignParent(this);
        }
    }


    public bool Equals(BidNode? other) {
        if (other == null) {
            return false;
        }

        return NodeId.Equals(other.NodeId);
    }


    public bool EqualsByColorAndValue(Bid? other) {
        if (other == null) {
            return false;
        }

        if (Type == BidType.Pass && other.Type == Type) {
            return true;
        }

        return Color == other.Color && Value == other.Value;
    }


    public bool EqualsByColorAndValue(int? value, BidColor color) {
        return Color == color && Value == value;
    }


    /// <summary>
    /// Sprawdzenie, czy nowa odzywka z freestylu nie równa się niczemu wśród rodzeństwa oraz równoległych gałęzi.
    /// </summary>
    /// <param name="branchHead"></param>
    /// <returns></returns>
    public BidNode? AssertFreestyleIsntConfusing(Root openings, BidNode branchHead) {
        // Ścieżka do heada gałęzi.
        var path = branchHead.GetPath();

        // Idenyczne heady z innych gałęzi.
        var sameHeads = openings.GetNodesOnPath(path);

        // Fallback.
        if (sameHeads.Count == 0) {
            return this;
        }

        foreach (var head in sameHeads) {
            foreach (var node in branchHead.NextBids) {
                if (EqualsByColorAndValue(node)) {
                    return null;
                }
            }
        }

        return this;
    }


    public bool IsGameForcing() {
        if (GameForcing) {
            return true;
        }

        var parent = Parent;
        while (parent != null) {
            if (parent.GameForcing) {
                return true;
            }
            parent = parent.Parent;
        }

        return false;
    }


    /// <summary>Wyliczana z <see cref="Interjections"/>, więc nie jest serializowana.</summary>
    [JsonIgnore, TextJsonIgnore]
    public bool HasInterjections => Interjections.Count > 0;


    /// <summary>
    /// Czy odzywka obowiązuje po wtrąceniu, które faktycznie padło. Brak wtrącenia (<see langword="null"/>) nie pasuje
    /// do niczego - odzywki bez wtrąceń rozpoznaje się po <see cref="HasInterjections"/>.
    /// </summary>
    public bool AcceptsInterjection(Bid? actual) =>
        actual != null && Interjections.Any(e => e.Equals(actual));


    /// <summary>
    /// Zostawia tylko te warianty odzywek, które obowiązują po wtrąceniu <paramref name="actual"/>. Rozstrzyga osobno dla
    /// każdej odzywki: gdy któryś jej wariant przewiduje to wtrącenie, zostają tylko takie warianty, w przeciwnym razie
    /// zostają warianty bez wtrąceń.
    /// </summary>
    /// <remarks>
    /// Z tej samej reguły korzysta wybór własnej odzywki i odczytanie odzywki partnera, więc obaj partnerzy przypisują
    /// odzywce to samo znaczenie. 
    /// </remarks>
    public static List<BidNode> FilterByInterjection(IEnumerable<BidNode> nodes, Bid? actual) => nodes
        .GroupBy(e => e.GetBidCode())
        .SelectMany(group => {
            var interjected = group.Where(e => e.AcceptsInterjection(actual)).ToList();
            return interjected.Count > 0 ? interjected : group.Where(e => !e.HasInterjections);
        })
        .ToList();


    public bool Equals(BidNode? x, BidNode? y) {
        return x?.Equals(y) ?? true;
    }


    public int GetHashCode([DisallowNull] BidNode obj) {
        return obj.NodeId.GetHashCode();
    }


    public int CompareTo(BidNode? other) {
        return base.CompareTo(other);
    }
}
