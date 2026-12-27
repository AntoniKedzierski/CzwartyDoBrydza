using System.Reflection;
using System.Runtime.InteropServices;
using Cdb.Engine.Native;

namespace Cdb.EngineTests.Native;

/// <summary>A test that needs the Rust engine. It is skipped, and says so, on a machine where the engine has not been built.</summary>
public sealed class NativeFactAttribute : FactAttribute {

    public NativeFactAttribute() {
        if (NativeEngine.Handle == 0) {
            Skip = "The Rust engine is not built. Run cargo build --release in Cdb.Engine.";
        }
    }
}

/// <summary><see cref="NativeFactAttribute"/> for a test with data.</summary>
public sealed class NativeTheoryAttribute : TheoryAttribute {

    public NativeTheoryAttribute() {
        if (NativeEngine.Handle == 0) {
            Skip = "The Rust engine is not built. Run cargo build --release in Cdb.Engine.";
        }
    }
}


internal static class NativeEngine {

    /// <summary>The loaded library, zero when there is none next to the tests.</summary>
    public static readonly nint Handle =
        NativeLibrary.TryLoad(NativeMethods.Library, Assembly.GetExecutingAssembly(), DllImportSearchPath.AssemblyDirectory, out var handle) ? handle : 0;
}
