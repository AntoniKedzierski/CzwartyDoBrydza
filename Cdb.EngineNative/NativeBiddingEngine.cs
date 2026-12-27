namespace Cdb.Engine.Native;

internal sealed unsafe class NativeBiddingEngine : IBiddingEngine {

    private readonly EngineHandle _handle;

    public IBiddingSystem System { get; }


    public NativeBiddingEngine(HostHandle host, NativeBiddingSystem system) {
        nint engine, memory = 0;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_open_engine(host, system.Handle, &engine, &memory));
        _handle = new EngineHandle(engine);
        System = system;
    }


    public CallDecision NextCall(Hand hand, Auction auction) {
        var calls = auction.ToNative();
        nint memory = 0;
        CdbDecision decision;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_next_call(_handle, hand.Bits, &calls, &decision, &memory));
        return decision.ToContract();
    }


    public BiddingResult BidOut(Deal deal) {
        ArgumentNullException.ThrowIfNull(deal);

        var hands = deal.ToNative();
        var decisions = stackalloc CdbDecision[IBiddingEngine.MaxCalls];
        nint memory = 0;
        int count;
        CdbContract contract;
        CdbText failure;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_bid_out(_handle, &hands, decisions, &count, &contract, &failure, &memory));

        var calls = new CallDecision[count];
        for (var index = 0; index < count; index++) {
            calls[index] = decisions[index].ToContract();
        }

        return new BiddingResult(calls, contract.ToContract(), failure.Read());
    }


    public PracticeDeal? DealForPractice(PracticeRequest request) {
        ArgumentNullException.ThrowIfNull(request);

        // Only as many fit in the struct, and there are no more at a table.
        if (request.Seats.Count > 4) {
            throw new EngineException(EngineError.InvalidRequest, "There are only four seats.");
        }

        var seed = request.Seed.ToUtf8();
        var convention = request.Convention.ToUtf8();
        nint memory = 0;
        byte found, seat;
        CdbDeal deal;

        fixed (byte* pinnedSeed = seed, pinnedConvention = convention) {
            var practice = new CdbPractice {
                Seed = seed.ToText(pinnedSeed),
                Convention = convention.ToText(pinnedConvention),
                Index = request.Index,
                Role = (byte)request.Role,
                SeatCount = (byte)request.Seats.Count,
                HasOpening = request.OpeningId == null ? (byte)0 : (byte)1,
                HasDefence = request.DefenceId == null ? (byte)0 : (byte)1
            };

            request.OpeningId?.TryWriteBytes(new Span<byte>(practice.OpeningId, 16), bigEndian: true, out _);
            request.DefenceId?.TryWriteBytes(new Span<byte>(practice.DefenceId, 16), bigEndian: true, out _);
            for (var index = 0; index < request.Seats.Count; index++) {
                practice.Seats[index] = (byte)request.Seats[index];
            }

            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_deal_for_practice(_handle, &practice, &found, &deal, &seat, &memory));
            return found == 0 ? null : new PracticeDeal(deal.ToContract(), (PlayerPosition)seat);
        }
    }


    public CallMeaning Explain(Auction auction) {
        var calls = auction.ToNative();
        nint memory = 0;
        CdbDecision meaning;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_explain(_handle, &calls, &meaning, &memory));
        return new CallMeaning(meaning.FromSystem != 0, meaning.Explanation.Read()!);
    }


    public CallWarning? Check(Hand hand, Auction auction) {
        var calls = auction.ToNative();
        nint memory = 0;
        byte wrong;
        CdbText promised;
        CdbDecision suggested;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_check(_handle, hand.Bits, &calls, &wrong, &promised, &suggested, &memory));
        return wrong == 0 ? null : new CallWarning(promised.Read(), wrong == 1 ? suggested.ToContract() : null);
    }


    public Card OpeningLead(Hand hand, Auction auction) {
        var calls = auction.ToNative();
        nint memory = 0;
        byte card;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_opening_lead(_handle, hand.Bits, &calls, &card, &memory));
        return Card.FromIndex(card);
    }
}
