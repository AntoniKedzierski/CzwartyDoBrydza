using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;

namespace Cdb.Engine.Native;

/// <summary>
/// The functions of the Rust engine, in the order of <c>Cdb.Engine/src/ffi/mod.rs</c>. The rules are in section 10 of
/// <c>Cdb.Engine/docs/engine-contract.md</c>. A handle passed as an argument is kept open for the length of the call.
/// </summary>
internal static unsafe partial class NativeMethods {

    public const string Library = "cdb_engine";

    public const uint AbiVersion = 2;

    public const int Ok = 0;
    public const int Panic = 100;
    public const int BadArgument = 101;
    public const int Cancelled = 102;
    public const int HostClosed = 103;


    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial uint cdb_abi_version();


    // --- Memory ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_message(nint memory, CdbText* message);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_free_memory(nint memory);


    // --- Host ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_open_host(int workers, int tableMb, int maximumTableMb, byte largeTable, byte enabled, nint* host, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_close_host(nint host);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_describe_auction(CdbAuction* auction, CdbStatus* status, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_generate_deals(CdbText seed, int count, CdbDeal* deals, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_describe_hand(ulong hand, int* points, int* highCardPoints, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_describe_pair(CdbDeal* deal, CdbContract* contract, int* points, int* trumps, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_score(CdbContract* contract, byte vulnerable, int* score, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_imps(int difference, int* imps, nint* memory);


    // --- Double dummy ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_describe_solver(HostHandle host, int* bits, int* cores, CdbText* version, CdbText* platform, CdbText* details, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_solve(HostHandle host, CdbDeal* deal, void* context, delegate* unmanaged[Cdecl]<void*, int, byte*, CdbText, void> solved, ulong* ticket, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_cancel(HostHandle host, ulong ticket);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_analyse(HostHandle host, byte* tricks, byte dealer, byte vulnerability, CdbContract* contract, CdbContract* contracts, CdbAnalysis* analysis, nint* memory);


    // --- System ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_load_system(CdbText document, nint* system, CdbText* name, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_close_system(nint system);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_dump_system(SystemHandle system, byte indented, CdbText* document, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_find_bid(SystemHandle system, byte defence, byte* nodeId, CdbText* node, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_has_convention(SystemHandle system, CdbText name, byte* found, nint* memory);


    // --- Engine ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_open_engine(HostHandle host, SystemHandle system, nint* engine, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_close_engine(nint engine);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_next_call(EngineHandle engine, ulong hand, CdbAuction* auction, CdbDecision* decision, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_bid_out(EngineHandle engine, CdbDeal* deal, CdbDecision* decisions, int* count, CdbContract* contract, CdbText* failure, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_explain(EngineHandle engine, CdbAuction* auction, CdbDecision* meaning, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_check(EngineHandle engine, ulong hand, CdbAuction* auction, byte* wrong, CdbText* promised, CdbDecision* suggested, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_opening_lead(EngineHandle engine, ulong hand, CdbAuction* auction, byte* card, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_deal_for_practice(EngineHandle engine, CdbPractice* practice, byte* found, CdbDeal* deal, byte* seat, nint* memory);


    // --- Editor ---

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_generate_system(CdbText document, CdbText rules, CdbText* system, CdbText* conflicts, nint* memory);

    [LibraryImport(Library), UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    public static partial int cdb_validate_system(CdbText document, CdbText* issues, nint* memory);
}
