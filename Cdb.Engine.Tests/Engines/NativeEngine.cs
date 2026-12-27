#if NATIVE_ENGINE
using Cdb.Engine;
using Cdb.Engine.Native;

namespace Cdb.EngineTests.Engines;

public static partial class TestHosts {

    public static readonly Func<SolverOptions, IEngineHost> Native = options => new NativeEngineHost(options);

    static partial void AddNative(List<Func<SolverOptions, IEngineHost>> hosts) => hosts.Add(Native);
}


public sealed class NativeBiddingEngineTests() : BiddingEngineTests(TestHosts.Native);

public sealed class NativeDealAnalysisTests() : DealAnalysisTests(TestHosts.Native);

public sealed class NativeEngineHostTests() : EngineHostTests(TestHosts.Native);

public sealed class NativePracticeDealingTests() : PracticeDealingTests(TestHosts.Native);

public sealed class NativeSystemDocumentTests() : SystemDocumentTests(TestHosts.Native);
#endif
