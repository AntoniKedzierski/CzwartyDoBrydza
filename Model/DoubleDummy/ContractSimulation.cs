using Model.Bidding;
using Model.Bidding.AI.Eval;
using Model.Enums;
using Model.Helpers;
using Model.Scoring;

namespace Model.DoubleDummy;

/// <summary>Kontrakt pary symulowanej, z ręki, która go rozgrywa.</summary>
public record SimulatedContract(PlayerPosition Declarer, int Level, BidColor Denomination);

/// <summary>
/// Losuje rozdania zgodne z siłą połączonych rąk pary i liczy, w ilu z nich każdy jej kontrakt jest do ugrania.
/// </summary>
/// <remarks>
/// Rozdanie jest losowane z rozkładu jednostajnego <b>po wszystkich rozdaniach spełniających warunki</b> - talia jest tasowana
/// w całości, a rozdanie, w którym para nie spełnia warunków, jest odrzucane. To jest dokładnie rozkład warunkowy: przy
/// ustalonych 26 kartach pary każdy podział pozostałych 26 kart między przeciwników jest równie prawdopodobny, więc układ
/// brakujących kart wychodzi z rozkładu hipergeometrycznego (przy pięciu brakujących: 3-2 w 67,8%, 4-1 w 28,3%, 5-0 w 3,9%).
/// Jednostajny byłby rozkład po <i>układach</i>, a nie po rozdaniach - i ten byłby błędny.
/// </remarks>
public static class ContractSimulation {

    /// <summary>Ile tasowań wolno zużyć na całe losowanie, zanim warunki zostaną uznane za praktycznie niespełnialne.</summary>
    private const int MaxAttempts = 5_000_000;

    private static readonly Card[] Deck = Enum.GetValues<CardColor>()
        .SelectMany(color => Enum.GetValues<CardValue>().Select(value => new Card(value, color)))
        .ToArray();


    /// <param name="pair">Siła połączonych rąk pary: punkty, długości kolorów, opcjonalnie asy i króle. Przeciwnicy bez warunków.</param>
    /// <param name="side">Para, której kontrakty są liczone.</param>
    /// <param name="vulnerability">Stan założeń - decyduje o karze za wpadkę.</param>
    /// <param name="deals">Ile rozdań wylosować.</param>
    /// <param name="threads">Ile rozdań liczyć jednocześnie. Każdy wątek trzyma własny solver DDS i jego tablicę transpozycji.</param>
    /// <param name="penaltyLimit">
    /// Wpadka z kontrą kosztująca najwyżej tyle punktów też liczy się jako ugrana. Brak - liczy się tylko realizacja kontraktu.
    /// </param>
    /// <param name="seed">Ziarno losowania. To samo ziarno i te same warunki dają te same rozdania, niezależnie od liczby wątków.</param>
    /// <returns>Dla każdego kontraktu od 1 do 7, w każdym mianie i z każdej ręki pary - w ilu rozdaniach jest ugrany.</returns>
    public static Dictionary<SimulatedContract, int> Run(DoubleDummySolver solver, HandEvaluation pair, Pair side, Vulnerability vulnerability, int deals, int threads, int? penaltyLimit = null, int seed = 0) {
        var sampled = Deal(pair, side, deals, new Random(seed));
        var tables = new DoubleDummyTable[sampled.Count];
        Parallel.For(0, sampled.Count, new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, threads) }, i => tables[i] = solver.Solve(sampled[i]));

        var vulnerable = vulnerability == Vulnerability.Both || vulnerability == (side == Pair.NorthSouth ? Vulnerability.NorthSouth : Vulnerability.EastWest);
        var result = new Dictionary<SimulatedContract, int>();

        foreach (var declarer in side.Seats()) {
            foreach (var denomination in DoubleDummyTable.Denominations) {
                for (var level = 1; level <= 7; level++) {
                    result[new SimulatedContract(declarer, level, denomination)] = tables.Count(table => Fulfilled(table.Tricks(declarer, denomination), level, vulnerable, penaltyLimit));
                }
            }
        }

        return result;
    }


    /// <summary>Rozdania, w których para <paramref name="side"/> spełnia warunki <paramref name="pair"/>, wylosowane jednostajnie spośród wszystkich takich rozdań.</summary>
    public static List<Dictionary<PlayerPosition, Hand>> Deal(HandEvaluation pair, Pair side, int count, Random random) {
        var cards = (Card[])Deck.Clone();
        var seats = side.Seats();
        var opponents = side.Opponents().Seats();
        var deals = new List<Dictionary<PlayerPosition, Hand>>(count);

        for (var attempt = 0; deals.Count < count; attempt++) {
            if (attempt == MaxAttempts) {
                throw new InvalidOperationException($"Po {MaxAttempts} tasowaniach znaleziono tylko {deals.Count} z {count} rozdań spełniających warunki pary - warunki są zbyt wąskie albo sprzeczne.");
            }

            random.Shuffle(cards);
            if (!MatchesShape(pair, cards)) {
                continue;
            }

            var first = new Hand(cards[..13]);
            var second = new Hand(cards[13..26]);
            if (!InRange(first.Points + second.Points, pair.Points)) {
                continue;
            }

            deals.Add(new Dictionary<PlayerPosition, Hand> {
                [seats[0]] = first,
                [seats[1]] = second,
                [opponents[0]] = new Hand(cards[26..39]),
                [opponents[1]] = new Hand(cards[39..])
            });
        }

        return deals;
    }


    /// <summary>Długości kolorów, asy i króle pary - liczone wprost z 26 kart, zanim opłaci się budować z nich ręce.</summary>
    private static bool MatchesShape(HandEvaluation pair, Card[] cards) {
        Span<int> lengths = stackalloc int[4];
        var aces = 0;
        var kings = 0;

        for (var i = 0; i < 26; i++) {
            lengths[(int)cards[i].Color]++;
            aces += cards[i].Value == CardValue.Ace ? 1 : 0;
            kings += cards[i].Value == CardValue.King ? 1 : 0;
        }

        return InRange(lengths[(int)CardColor.Spades], pair.Spades)
            && InRange(lengths[(int)CardColor.Hearts], pair.Hearts)
            && InRange(lengths[(int)CardColor.Diamonds], pair.Diamonds)
            && InRange(lengths[(int)CardColor.Clubs], pair.Clubs)
            && (pair.Aces == null || pair.Aces == aces)
            && (pair.Kings == null || pair.Kings == kings);
    }


    private static bool Fulfilled(int tricks, int level, bool vulnerable, int? penaltyLimit) {
        var underTricks = level + 6 - tricks;
        return underTricks <= 0 || penaltyLimit != null && BridgeScoring.Penalty(underTricks, vulnerable, Doubling.Doubled) <= penaltyLimit;
    }


    private static bool InRange(int value, NumberRange? range) => (range?.Lower == null || value >= range.Lower) && (range?.Upper == null || value <= range.Upper);
}
