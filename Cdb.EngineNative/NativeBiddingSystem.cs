using System.Text.Json;

namespace Cdb.Engine.Native;

internal sealed unsafe class NativeBiddingSystem : IBiddingSystem {

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    public SystemHandle Handle { get; }

    public string Name { get; }


    private NativeBiddingSystem(SystemHandle handle, string name) {
        Handle = handle;
        Name = name;
    }


    public static NativeBiddingSystem Load(string json) {
        var document = json.ToUtf8();
        nint system, memory = 0;
        CdbText name;

        fixed (byte* pinned = document) {
            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_load_system(document.ToText(pinned), &system, &name, &memory));
            return new NativeBiddingSystem(new SystemHandle(system), name.Read()!);
        }
    }


    public string Dump(bool indented = false) {
        nint memory = 0;
        CdbText document;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_dump_system(Handle, indented ? (byte)1 : (byte)0, &document, &memory));
        return document.Read()!;
    }


    public SystemBid? FindOpening(Guid nodeId) => Find(nodeId, defence: false);

    public SystemBid? FindDefence(Guid nodeId) => Find(nodeId, defence: true);


    public bool HasConvention(string name) {
        ArgumentNullException.ThrowIfNull(name);
        var text = name.ToUtf8();
        nint memory = 0;
        byte found;

        fixed (byte* pinned = text) {
            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_has_convention(Handle, text.ToText(pinned), &found, &memory));
            return found != 0;
        }
    }


    private SystemBid? Find(Guid nodeId, bool defence) {
        var id = stackalloc byte[16];
        nodeId.TryWriteBytes(new Span<byte>(id, 16), bigEndian: true, out _);
        nint memory = 0;
        CdbText node;

        using var answer = new Answer(&memory);
        answer.Check(NativeMethods.cdb_find_bid(Handle, defence ? (byte)1 : (byte)0, id, &node, &memory));
        return node.Read() is string json ? JsonSerializer.Deserialize<Bid>(json, Json)!.ToContract() : null;
    }


    /// <summary>What is read out of a bid of the document. The interjections there have the same shape as the bid itself.</summary>
    private sealed record Bid(Guid NodeId, BidType Type, BidColor Color, int? Value, string? Condition, string? Convention, string? Description, Bid[]? Interjections) {

        private Call Call => new(Type, Color, Value);

        public SystemBid ToContract() => new(NodeId, Call, Condition, Convention, Description, [.. (Interjections ?? []).Select(bid => bid.Call)]);
    }
}
