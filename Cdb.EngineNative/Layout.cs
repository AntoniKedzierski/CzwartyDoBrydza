using System.Runtime.InteropServices;

namespace Cdb.Engine.Native;

// Every struct that crosses the C ABI. The same ones are in Cdb.Engine/src/ffi/layout.rs, and both files are checked against
// Cdb.Engine/abi-layout.txt: change all three together and raise the ABI version.
//
// Numbers of enums are those of the contract. A call is 0 pass, 1 double, 2 redouble, and 3 + (level - 1) * 5 + (color - 1) for a
// bid, so 3 is 1♣ and 37 is 7NT. Node ids are in the byte order they are written in, which .NET calls big-endian.

/// <summary>UTF-8 text that somebody else owns. No text at all is a null pointer.</summary>
[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbText {
    public byte* Ptr;
    public nuint Len;
}

/// <summary>Bit <c>color * 13 + value</c> for every card held. The hands are north, east, south, west.</summary>
[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbDeal {
    public fixed ulong Hands[4];
    public byte Dealer;
}

[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbAuction {
    public byte Dealer;
    public byte Count;
    public fixed byte Calls[62];
}

/// <summary>A contract, with its result where there is one. Level 0 means that there is no contract.</summary>
[StructLayout(LayoutKind.Sequential)]
internal struct CdbContract {
    /// <summary>Points to the pair the contract is listed for.</summary>
    public int Score;
    /// <summary>A seat, or 4 north-south and 5 east-west when either hand of the pair will do.</summary>
    public byte Declarer;
    public byte Level;
    public byte Color;
    /// <summary>0 undoubled, 1 doubled, 2 redoubled.</summary>
    public byte Doubling;
    public byte Tricks;
}

/// <summary>Where an auction stands. The lowest levels go from clubs to no trump, 8 when a color is gone.</summary>
[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbStatus {
    public CdbContract Contract;
    public fixed byte LowestLevel[5];
    public byte Completed;
    public byte CanDouble;
    public byte CanRedouble;
}

/// <summary>A call and what it means. The node id counts only when the call is from the system.</summary>
[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbDecision {
    public CdbText Explanation;
    public CdbText Convention;
    public fixed byte NodeId[16];
    public byte FromSystem;
    public byte Call;
}

[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbPractice {
    public CdbText Seed;
    public CdbText Convention;
    public fixed byte OpeningId[16];
    public fixed byte DefenceId[16];
    public int Index;
    public byte HasOpening;
    public byte HasDefence;
    /// <summary>0 opener, 1 responder.</summary>
    public byte Role;
    public byte SeatCount;
    public fixed byte Seats[4];
}

/// <summary>What a deal was worth, next to the contracts <c>cdb_analyse</c> lists. In the pairs of values north-south comes first.</summary>
[StructLayout(LayoutKind.Sequential)]
internal unsafe struct CdbAnalysis {
    public int ParScore;
    /// <summary>Points the auction cost each pair, and why. Reason 0 means that it cost nothing.</summary>
    public fixed int Lost[2];
    public fixed byte Miss[2];
    public byte ParCount;
    /// <summary>Undertricks of taking the contract away, in the order of a trick table, -1 where there is no answer.</summary>
    public fixed sbyte Down[20];
}
