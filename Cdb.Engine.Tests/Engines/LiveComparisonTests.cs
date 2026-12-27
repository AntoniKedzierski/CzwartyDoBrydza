#if NATIVE_ENGINE
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;
using Cdb.Engine;
using Cdb.Engine.Native;
using Cdb.EngineTests.Native;
using Model.Bidding;
using Model.Bidding.AI;
using Model.Bidding.AI.Engine;
using Model.Bidding.Bids;
using Model.Bidding.Generator;
using Model.Bidding.Validation;
using static Cdb.EngineTests.TestSystem;
using NativeAnswer = Cdb.Engine.Native.Answer;
using Auction = Cdb.Engine.Auction;
using Contract = Cdb.Engine.Contract;

namespace Cdb.EngineTests.Engines;

/// <summary>
/// Both engines asked the same questions about the same random deals. The first difference is reported with everything needed to ask
/// again. <c>LIVE_DEALS</c> sets the number of deals per system and <c>LIVE_SEED</c> gives other ones.
/// </summary>
public sealed class LiveComparisonTests : IDisposable {

    private static readonly int Deals = int.TryParse(Environment.GetEnvironmentVariable("LIVE_DEALS"), out var deals) ? deals : 2000;
    private static readonly string Seed = Environment.GetEnvironmentVariable("LIVE_SEED") ?? "live";

    /// <summary>Half of the machine is left to whoever is working on it.</summary>
    private static readonly int Threads = Math.Max(1, Environment.ProcessorCount / 2);

    private static readonly JsonSerializerOptions Json = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    private readonly IEngineHost _legacy = TestHosts.Legacy(new SolverOptions { MaxConcurrency = 4 });
    private readonly IEngineHost _native = TestHosts.Native(new SolverOptions { MaxConcurrency = 4 });

    public static TheoryData<string> Systems => [.. SeedNames];


    public void Dispose() {
        _legacy.Dispose();
        _native.Dispose();
    }


    [Theory]
    [MemberData(nameof(Systems))]
    public void Engines_bid_the_same(string name) => CompareBidding(SeedJson(name), $"{Seed} {name}", Deals);


    /// <summary>The frozen systems use few features of the tree. Changed at random they reach the rest, invalid bids included.</summary>
    [Theory]
    [MemberData(nameof(Systems))]
    public void Engines_bid_the_same_with_damaged_systems(string name) {
        for (var index = 0; index < Math.Max(10, Deals / 1000); index++) {
            var seed = $"{Seed} damaged {name} {index}";
            CompareBidding(Damaged(name, seed), seed, 100);
        }
    }


    [Theory]
    [MemberData(nameof(Systems))]
    public void Engines_deal_the_same_for_practice(string name) {
        var (legacy, native) = Engines(SeedJson(name));
        var tree = Seed(name);
        var openings = tree.Openings().Bids.Select(bid => bid.NodeId).ToArray();
        var defences = tree.Defences()!.Bids.Select(bid => bid.NodeId).ToArray();
        var conventions = tree.AllNodes().Select(bid => bid.Convention).Where(convention => !string.IsNullOrWhiteSpace(convention)).Distinct().ToArray();

        FindDifference(Math.Min(Deals / 4, 5000), index => {
            var random = RandomFor($"{Seed} practice", index);
            var searched = index % 20 == 0;
            var request = new PracticeRequest {
                Seed = $"{Seed} {index}",
                Index = random.Next(1000),
                Role = (PracticeRole)random.Next(2),
                Seats = [.. Enum.GetValues<PlayerPosition>().Where(_ => random.Next(2) == 0)],
                OpeningId = random.Next(3) > 0 ? openings[random.Next(openings.Length)] : null,
                DefenceId = searched && random.Next(3) == 0 && defences.Length > 0 ? defences[random.Next(defences.Length)] : null,
                Convention = searched && random.Next(2) == 0 && conventions.Length > 0 ? conventions[random.Next(conventions.Length)] : null
            };

            var expected = Say(() => legacy.DealForPractice(request));
            var actual = Say(() => native.DealForPractice(request));

            // The search is cut off by a clock, so the quicker engine may find what the other had no time for.
            return expected == "null" && actual != "null" ? null : Difference(JsonSerializer.Serialize(request, Json), expected, actual);
        });
    }


    [Fact]
    public async Task Engines_solve_and_score_the_same() {
        var deals = _legacy.GenerateDeals(Math.Min(Deals / 40, 1000), $"{Seed} solver");

        await Parallel.ForEachAsync(deals.Select((deal, index) => (index, deal)), new ParallelOptions { MaxDegreeOfParallelism = 8 }, async (entry, _) => {
            var (index, deal) = entry;
            var tables = await Task.WhenAll(_legacy.SolveAsync(deal), _native.SolveAsync(deal));
            var random = RandomFor($"{Seed} analysis", index);

            Assert.Equal(Numbers(tables[0]), Numbers(tables[1]));

            foreach (var vulnerability in Enum.GetValues<Vulnerability>()) {
                var doubling = random.Next(3);
                var contract = new Contract((PlayerPosition)random.Next(4), random.Next(1, 8), (BidColor)random.Next(1, 6), doubling == 1, doubling == 2);

                Same(deal, host => host.Analyse(tables[0], deal.Dealer, vulnerability, contract));
                Same(deal, host => host.Analyse(tables[0], deal.Dealer, vulnerability));
                Same(deal, host => host.DescribePair(deal, contract));
                Same(deal, host => host.DescribeHand(deal.North));
                Same(deal, host => Enumerable.Range(0, 14).Select(tricks => host.Score(contract, tricks, vulnerability == Vulnerability.Both)));
            }
        });
    }


    [Theory]
    [MemberData(nameof(Systems))]
    public void Editors_answer_the_same_about_damaged_systems(string name) {
        FindDifference(Math.Max(20, Math.Min(Deals / 100, 500)), index => {
            var seed = $"{Seed} edited {name} {index}";
            var document = index == 0 ? SeedJson(name) : Damaged(name, seed);
            var rules = Rules(index);

            var issues = JsonSerializer.Serialize(new TreeValidator().Validate(Linked(document)), EditorJson);
            var tree = SystemGenerator.Regenerate(BiddingSystemJson.LoadSystem(document)!, rules, out var conflicts);

            return Difference($"{seed}, validator", issues, Validate(document)!)
                ?? Difference(
                    $"{seed}, generator",
                    (BiddingSystemJson.DumpSystem(tree), JsonSerializer.Serialize(conflicts, EditorJson)).ToString(),
                    Regenerate(document, JsonSerializer.Serialize(rules, EditorJson)).ToString());
        });
    }


    /// <summary>Every call of the auctions the engines bid themselves, and of random ones nobody sane would bid.</summary>
    private void CompareBidding(string document, string seed, int count) {
        var (legacy, native) = Engines(document);
        var deals = _legacy.GenerateDeals(count, seed);

        Assert.Equal(deals, _native.GenerateDeals(count, seed));

        FindDifference(count, index => {
            var deal = deals[index];
            var about = $"seed '{seed}', deal {index}, dealer {deal.Dealer}, N {deal.North}, E {deal.East}, S {deal.South}, W {deal.West}";
            var own = Say(() => legacy.BidOut(deal));

            return Difference(about, own, Say(() => native.BidOut(deal)))
                ?? Walk(new Auction(deal.Dealer, own.StartsWith('!') ? [] : legacy.BidOut(deal).Calls.Select(decision => decision.Call)))
                ?? Walk(RandomAuction(deal.Dealer, RandomFor(seed, index)));

            string? Walk(Auction whole) {
                for (var length = 0; length <= whole.Calls.Count; length++) {
                    var auction = new Auction(whole.Dealer, whole.Calls.Take(length));
                    var last = length == 0 ? auction.Turn : auction.SeatOf(length - 1);

                    var difference = Ask("next call", engine => engine.NextCall(deal[auction.Turn], auction))
                        ?? Ask("explanation", engine => engine.Explain(auction))
                        ?? Ask("warning", engine => engine.Check(deal[last], auction))
                        ?? Difference($"{about}, status of {auction}", Say(() => Status(_legacy, auction)), Say(() => Status(_native, auction)));
                    if (difference != null) {
                        return difference;
                    }

                    string? Ask<T>(string what, Func<IBiddingEngine, T> ask) => Difference($"{about}, {what} in {auction}", Say(() => ask(legacy)), Say(() => ask(native)));
                }

                return null;
            }
        });
    }


    private (IBiddingEngine Legacy, IBiddingEngine Native) Engines(string document) {
        var (legacy, native) = (_legacy.LoadSystem(document), _native.LoadSystem(document));
        Assert.Equal((legacy.Name, legacy.Dump(), legacy.Dump(indented: true)), (native.Name, native.Dump(), native.Dump(indented: true)));
        return (_legacy.CreateEngine(legacy), _native.CreateEngine(native));
    }


    /// <summary>Keeps low, so that auctions get long and take many turns.</summary>
    private Auction RandomAuction(PlayerPosition dealer, Random random) {
        var auction = new Auction(dealer);

        while (auction.Calls.Count < 30 && _legacy.DescribeAuction(auction) is { Completed: false, Legal: var legal }) {
            var color = (BidColor)random.Next(1, 6);
            var level = legal.MinimumLevel[color] + (random.Next(6) == 0 ? 1 : 0);

            auction = auction.With(random.Next(10) switch {
                0 when legal.CanDouble => Call.Double,
                0 when legal.CanRedouble => Call.Redouble,
                < 5 when level <= 7 => Call.Bid(level, color),
                _ => Call.Pass
            });
        }

        return auction;
    }


    /// <summary>A twentieth of the bids gets one random change each. The ids stay, so a second damage of the same seed is the same.</summary>
    private static string Damaged(string name, string seed) {
        var tree = Seed(name);
        var random = RandomFor(seed, 0);
        var nodes = tree.AllNodes().ToArray();

        foreach (var node in nodes.Where(_ => random.Next(20) == 0)) {
            NumberRange Range(int limit) => new(random.Next(3) == 0 ? null : random.Next(limit), random.Next(3) == 0 ? null : random.Next(limit));

            switch (random.Next(20)) {
                case 0: node.PointsRange = Range(30); break;
                case 1: node.SpadesCardRange = Range(9); break;
                case 2: node.HeartsCardRange = Range(9); break;
                case 3: node.DiamondsCardRange = Range(9); break;
                case 4: node.ClubsCardRange = Range(9); break;
                case 5: node.SpadesStops = random.Next(3); break;
                case 6: node.ClubsStops = random.Next(5) / 2m; break;
                case 7: node.Aces = random.Next(5); break;
                case 8: node.Kings = random.Next(5); break;
                case 9: node.IsDisabled = !node.IsDisabled; break;
                case 10: node.Priority = random.Next(-3, 4); break;
                case 11: node.IsPreferred = !node.IsPreferred; break;
                case 12: node.OutputGameColor = (Model.Enums.BidColor)random.Next(1, 6); break;
                case 13: node.InputBidColor = (Model.Enums.BidColor)random.Next(1, 6); break;
                case 14: (node.SignOff, node.GameForcing, node.OneRoundForcing) = (random.Next(2) == 0, random.Next(2) == 0, random.Next(2) == 0); break;
                case 15: node.ContinuationNodeId = nodes[random.Next(nodes.Length)].NodeId; break;
                case 16: node.NextBids = []; break;
                case 17: node.Condition = nodes[random.Next(nodes.Length)].Condition; break;
                case 18: (node.Value, node.Color) = (random.Next(1, 8), (Model.Enums.BidColor)random.Next(1, 6)); break;
                case 19: node.RealizedGoal = Enum.GetValues<BiddingGoal>()[random.Next(Enum.GetValues<BiddingGoal>().Length)]; break;
            }
        }

        return BiddingSystemJson.DumpSystem(tree);
    }


    /// <summary>The rules the first system was generated from, each changed now and then.</summary>
    private static List<SystemRule> Rules(int index) {
        var rules = Seed(SeedNames[0]).Generator!;
        var random = RandomFor($"{Seed} rules", index);

        foreach (var rule in rules.Where(_ => index > 0 && random.Next(10) == 0)) {
            switch (random.Next(5)) {
                case 0: rule.PointsRange = new NumberRange(random.Next(20), null); break;
                case 1: rule.Priority = random.Next(5); break;
                case 2: rule.Bid.Suits = (SuitSet)random.Next(7); break;
                case 3: rule.Condition = "Kolor {kolor}"; break;
                case 4: rule.Bid.Jump = !rule.Bid.Jump; break;
            }
        }

        return rules;
    }


    private static BiddingSystem Linked(string document) {
        var tree = BiddingSystemJson.LoadSystem(document)!;
        tree.AssignParent();
        tree.AssignContinuations();
        return tree;
    }


    private static string Status(IEngineHost host, Auction auction) => JsonSerializer.Serialize(host.DescribeAuction(auction), Json);

    private static string Numbers(TrickTable table) {
        return string.Join(' ', Enum.GetValues<PlayerPosition>().SelectMany(seat => TrickTable.Denominations.Select(color => table[seat, color])));
    }


    private void Same<T>(Deal deal, Func<IEngineHost, T> ask) => Assert.Null(Difference(deal.ToString(), Say(() => ask(_legacy)), Say(() => ask(_native))));


    /// <summary>The answer or the error as text. An answer in JSON never starts with an exclamation mark.</summary>
    private static string Say<T>(Func<T> ask) {
        try {
            return JsonSerializer.Serialize(ask(), Json);
        }
        catch (EngineException exception) {
            return $"! {exception.Error}: {exception.Message}";
        }
    }


    private static string? Difference(string about, string expected, string actual) => expected == actual ? null : $"{about}\nC#   {expected}\nRust {actual}";


    /// <summary>Reports the difference with the lowest number, whichever thread came upon one first.</summary>
    private static void FindDifference(int count, Func<int, string?> compare) {
        var first = (Index: long.MaxValue, Text: "");
        var gate = new object();

        Parallel.For(0L, count, new ParallelOptions { MaxDegreeOfParallelism = Threads }, (index, loop) => {
            if (compare((int)index) is string difference) {
                loop.Break();
                lock (gate) {
                    first = index < first.Index ? (index, difference) : first;
                }
            }
        });

        Assert.True(first.Index == long.MaxValue, first.Text);
    }


    private static Random RandomFor(string seed, int index) => new(seed.Aggregate(index, (hash, letter) => unchecked(hash * 31 + letter)));


    // --- The editor has no place in the contract, so it is asked directly ---

    private static readonly JsonSerializerOptions EditorJson = new(JsonSerializerDefaults.Web) {
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        TypeInfoResolver = new DefaultJsonTypeInfoResolver(),
        Converters = { new JsonStringEnumConverter() }
    };


    private static unsafe string? Validate(string document) {
        nint memory = 0;
        CdbText issues;
        var text = document.ToUtf8();

        fixed (byte* pinned = text) {
            using var answer = new NativeAnswer(&memory);
            answer.Check(NativeMethods.cdb_validate_system(text.ToText(pinned), &issues, &memory));
            return issues.Read();
        }
    }


    private static unsafe (string? System, string? Conflicts) Regenerate(string document, string rules) {
        nint memory = 0;
        CdbText system, conflicts;
        var (text, rulesText) = (document.ToUtf8(), rules.ToUtf8());

        fixed (byte* pinned = text, pinnedRules = rulesText) {
            using var answer = new NativeAnswer(&memory);
            answer.Check(NativeMethods.cdb_generate_system(text.ToText(pinned), rulesText.ToText(pinnedRules), &system, &conflicts, &memory));
            return (system.Read(), conflicts.Read());
        }
    }
}
#endif
