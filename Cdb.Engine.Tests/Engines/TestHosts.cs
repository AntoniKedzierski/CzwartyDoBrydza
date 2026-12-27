using Cdb.Engine;

namespace Cdb.EngineTests.Engines;

/// <summary>
/// The engines behind the contract. Every test in this folder runs for each of them through a class like the ones below, and
/// <see cref="EngineProbe"/> compares each of them with Model.
/// </summary>
/// <remarks>
/// The Rust engine joins in a file of its own, <c>NativeEngine.cs</c>, under <c>#if NATIVE_ENGINE</c>. The project defines that symbol when
/// the library has been built.
/// </remarks>
public static partial class TestHosts {

    public static readonly Func<SolverOptions, IEngineHost> Legacy = options => new EngineHost(options);

    public static IEnumerable<Func<SolverOptions, IEngineHost>> All {
        get {
            var hosts = new List<Func<SolverOptions, IEngineHost>> { Legacy };
            AddNative(hosts);
            return hosts;
        }
    }


    static partial void AddNative(List<Func<SolverOptions, IEngineHost>> hosts);
}


public sealed class LegacyBiddingEngineTests() : BiddingEngineTests(TestHosts.Legacy);

public sealed class LegacyDealAnalysisTests() : DealAnalysisTests(TestHosts.Legacy);

public sealed class LegacyEngineHostTests() : EngineHostTests(TestHosts.Legacy);

public sealed class LegacyPracticeDealingTests() : PracticeDealingTests(TestHosts.Legacy);

public sealed class LegacySystemDocumentTests() : SystemDocumentTests(TestHosts.Legacy);
