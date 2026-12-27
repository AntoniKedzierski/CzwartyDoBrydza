namespace Cdb.Engine.Native;

/// <summary>Between the types of the contract and the structs of the C ABI. The enums share their numbers.</summary>
internal static unsafe class NativeMapping {

    /// <summary>A contract that a whole pair can play has 4 or 5 in place of the declarer.</summary>
    private const int EitherHand = 4;

    private const int MaxAuction = 62;

    private static readonly string[] Colors = ["", "♣", "♢", "♡", "♠", "NT"];


    public static CdbDeal ToNative(this Deal deal) {
        var result = new CdbDeal { Dealer = (byte)deal.Dealer };
        for (var seat = 0; seat < 4; seat++) {
            result.Hands[seat] = deal[(PlayerPosition)seat].Bits;
        }

        return result;
    }


    public static Deal ToContract(this CdbDeal deal) {
        return new Deal((PlayerPosition)deal.Dealer, new Hand(deal.Hands[0]), new Hand(deal.Hands[1]), new Hand(deal.Hands[2]), new Hand(deal.Hands[3]));
    }


    public static CdbAuction ToNative(this Auction auction) {
        ArgumentNullException.ThrowIfNull(auction);
        if (auction.Calls.Count > MaxAuction) {
            throw new EngineException(EngineError.BiddingFailed, "The auction did not finish within the allowed number of bids.");
        }

        var result = new CdbAuction { Dealer = (byte)auction.Dealer, Count = (byte)auction.Calls.Count };
        for (var index = 0; index < auction.Calls.Count; index++) {
            result.Calls[index] = auction.Calls[index].ToNative();
        }

        return result;
    }


    public static CdbContract ToNative(this Contract contract) {
        return new CdbContract {
            Declarer = (byte)contract.Declarer,
            Level = checked((byte)contract.Level),
            Color = (byte)contract.Color,
            Doubling = (byte)(contract.IsRedoubled ? 2 : contract.IsDoubled ? 1 : 0)
        };
    }


    public static Contract? ToContract(this CdbContract contract) {
        return contract.Level == 0
            ? null
            : new Contract((PlayerPosition)contract.Declarer, contract.Level, (BidColor)contract.Color, contract.Doubling == 1, contract.Doubling == 2);
    }


    public static CallDecision ToContract(this CdbDecision decision) {
        Guid? nodeId = decision.FromSystem == 0 ? null : new Guid(new ReadOnlySpan<byte>(decision.NodeId, 16), bigEndian: true);
        return new CallDecision(ToCall(decision.Call), nodeId, decision.Convention.Read(), decision.Explanation.Read());
    }


    public static DealAnalysis ToContract(this CdbAnalysis analysis, TrickTable table, PlayerPosition dealer, Vulnerability vulnerability, ReadOnlySpan<CdbContract> contracts) {
        var par = contracts[..analysis.ParCount].ToArray().Select(ToPar).ToArray();
        var cells = new List<TableCell>();

        foreach (var seat in Enum.GetValues<PlayerPosition>()) {
            foreach (var color in TrickTable.Denominations) {
                int tricks = table[seat, color], down = analysis.Down[cells.Count];
                cells.Add(new TableCell(seat, color, tricks, tricks > 6 ? tricks - 6 : null, down < 0 ? null : down));
            }
        }

        return new DealAnalysis(
            dealer,
            vulnerability,
            cells,
            analysis.ParScore,
            analysis.ParScore switch { > 0 => Pair.NorthSouth, < 0 => Pair.EastWest, _ => null },
            par.FirstOrDefault(contract => !contract.IsSacrifice) ?? par.FirstOrDefault(),
            par,
            ToBest(contracts[10], Pair.NorthSouth),
            ToBest(contracts[11], Pair.EastWest),
            ToDifference(analysis, Pair.NorthSouth),
            ToDifference(analysis, Pair.EastWest),
            ToPlayed(contracts[12]));
    }


    private static byte ToNative(this Call call) => call.Type switch {
        BidType.Pass => 0,
        BidType.Double => 1,
        BidType.Redouble => 2,
        _ => (byte)(3 + (call.Level!.Value - 1) * 5 + (int)call.Color - 1)
    };


    private static Call ToCall(byte code) => code switch {
        0 => Call.Pass,
        1 => Call.Double,
        2 => Call.Redouble,
        _ => Call.Bid((code - 3) / 5 + 1, (BidColor)((code - 3) % 5 + 1))
    };


    private static ParContract ToPar(CdbContract contract) {
        var over = Difference(contract);
        return new ParContract(
            PairOf(contract),
            contract.Declarer < EitherHand ? (PlayerPosition)contract.Declarer : null,
            contract.Level,
            (BidColor)contract.Color,
            contract.Tricks,
            Math.Max(0, over),
            Math.Max(0, -over),
            over < 0,
            Label(contract));
    }


    private static PairBest? ToBest(CdbContract contract, Pair pair) {
        if (contract.Level == 0) {
            return null;
        }

        var defends = PairOf(contract) != pair;
        return new PairBest(
            pair,
            (PlayerPosition)contract.Declarer,
            contract.Level,
            (BidColor)contract.Color,
            contract.Tricks,
            contract.Score,
            !defends && Difference(contract) < 0,
            defends,
            Label(contract));
    }


    private static BiddingDifference? ToDifference(CdbAnalysis analysis, Pair pair) {
        var reason = (BiddingMiss)analysis.Miss[(int)pair];
        return reason == BiddingMiss.None ? null : new BiddingDifference(pair, analysis.Lost[(int)pair], reason);
    }


    private static PlayedContract? ToPlayed(CdbContract contract) {
        return contract.Level == 0
            ? null
            : new PlayedContract(PairOf(contract), (PlayerPosition)contract.Declarer, contract.Level, (BidColor)contract.Color, contract.Tricks, Math.Max(0, -Difference(contract)), contract.Score);
    }


    /// <summary>North and south have even numbers, and so has the pair of them.</summary>
    private static Pair PairOf(CdbContract contract) => (Pair)(contract.Declarer % 2);

    private static int Difference(CdbContract contract) => contract.Tricks - contract.Level - 6;


    private static string Label(CdbContract contract) {
        var label = $"{contract.Level}{Colors[contract.Color]}";
        return Difference(contract) switch {
            0 => label,
            var over => $"{label} {over:+0;-0}"
        };
    }
}
