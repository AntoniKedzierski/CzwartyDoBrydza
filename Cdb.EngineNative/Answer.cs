using System.Text;

namespace Cdb.Engine.Native;

/// <summary>
/// The texts of one answer, freed on dispose, so whatever is read from the answer has to be copied before. Stands over the variable
/// the function got as its last parameter.
/// </summary>
internal readonly unsafe ref struct Answer(nint* memory) {

    public void Check(int status) {
        if (status == NativeMethods.Ok) {
            return;
        }

        CdbText message;
        NativeMethods.cdb_message(*memory, &message);
        throw ToException(status, message.Read());
    }


    public void Dispose() => NativeMethods.cdb_free_memory(*memory);


    public static Exception ToException(int status, string? message) => status switch {
        >= (int)EngineError.InvalidCard and <= (int)EngineError.InvalidRequest => new EngineException((EngineError)status, message ?? ""),
        NativeMethods.HostClosed => new ObjectDisposedException(nameof(NativeEngineHost)),
        _ => new InvalidOperationException($"The native engine failed with status {status}: {message}")
    };
}


internal static unsafe class TextExtensions {

    public static string? Read(this CdbText text) => text.Ptr == null ? null : Encoding.UTF8.GetString(text.Ptr, checked((int)text.Len));

    /// <summary>Ends with a zero, since a pointer to an empty array is null and would mean that there is no text.</summary>
    public static byte[]? ToUtf8(this string? text) => text == null ? null : Encoding.UTF8.GetBytes(text + '\0');

    public static CdbText ToText(this byte[]? utf8, byte* pinned) => new() { Ptr = pinned, Len = utf8 == null ? 0 : (nuint)utf8.Length - 1 };
}
