using System.Reflection;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using Cdb.Engine.Native;

namespace Cdb.EngineTests.Native;

public class AbiTests {

    /// <summary>The Rust side has the same test against the same file, so the two sides cannot drift apart unnoticed.</summary>
    [Fact]
    public void Layout_is_the_agreed_one() {
        using var reader = new StreamReader(typeof(AbiTests).Assembly.GetManifestResourceStream("abi-layout.txt")!);
        var agreed = reader.ReadToEnd().ReplaceLineEndings("\n").TrimEnd();

        Assert.Equal(agreed, string.Join('\n', [
            Describe<CdbText>(), Describe<CdbDeal>(), Describe<CdbAuction>(), Describe<CdbContract>(),
            Describe<CdbStatus>(), Describe<CdbDecision>(), Describe<CdbPractice>(), Describe<CdbAnalysis>()
        ]));
    }


    [NativeFact]
    public void Library_has_the_version_and_every_function_declared_here() {
        var declared = typeof(NativeMethods).GetMethods(BindingFlags.Static | BindingFlags.Public).Select(method => method.Name).ToArray();

        var missing = declared.Where(name => !NativeLibrary.TryGetExport(NativeEngine.Handle, name, out _)).ToArray();

        Assert.NotEmpty(declared);
        Assert.Empty(missing);
        Assert.Equal(NativeMethods.AbiVersion, NativeMethods.cdb_abi_version());
    }


    private static string Describe<T>() where T : unmanaged {
        var fields = typeof(T).GetFields(BindingFlags.Instance | BindingFlags.Public).OrderBy(field => field.MetadataToken);
        var size = Unsafe.SizeOf<T>();

        return $"{typeof(T).Name} size {size} align {Unsafe.SizeOf<AfterByte<T>>() - size}"
            + string.Concat(fields.Select(field => $"\n  {SnakeCase(field.Name)} at {Marshal.OffsetOf<T>(field.Name)} size {SizeOf(field.FieldType)}"));
    }


    private static int SizeOf(Type type) => type.IsPointer ? nint.Size : Marshal.SizeOf(type);


    private static string SnakeCase(string name) {
        return string.Concat(name.Select((letter, index) => char.IsUpper(letter) ? (index > 0 ? "_" : "") + char.ToLowerInvariant(letter) : letter.ToString()));
    }


    /// <summary>The value starts at the first address its alignment allows, which gives the alignment away.</summary>
    [StructLayout(LayoutKind.Sequential)]
    private struct AfterByte<T> where T : unmanaged {
        public byte First;
        public T Value;
    }
}
