using Cdb.Engine.Documents;

namespace Cdb.Engine.Native;

/// <summary>The generator and the validator of the Rust engine. Documents cross to it as JSON.</summary>
public sealed unsafe class NativeSystemEditor : ISystemEditor {

    public IReadOnlyList<ValidationIssue> Validate(BiddingSystem system) {
        ArgumentNullException.ThrowIfNull(system);

        var document = BiddingSystemJson.DumpSystem(system).ToUtf8();
        nint memory = 0;
        CdbText issues;

        fixed (byte* pinned = document) {
            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_validate_system(document.ToText(pinned), &issues, &memory));
            return BiddingSystemJson.Read<ValidationIssue[]>(issues.Read()!)!;
        }
    }


    public GeneratedSystem Generate(BiddingSystem system, IReadOnlyList<SystemRule> rules) {
        ArgumentNullException.ThrowIfNull(system);
        ArgumentNullException.ThrowIfNull(rules);

        var document = BiddingSystemJson.DumpSystem(system).ToUtf8();
        var newRules = BiddingSystemJson.Write(rules).ToUtf8();
        nint memory = 0;
        CdbText generated, conflicts;

        fixed (byte* pinned = document, pinnedRules = newRules) {
            using var answer = new Answer(&memory);
            answer.Check(NativeMethods.cdb_generate_system(document.ToText(pinned), newRules.ToText(pinnedRules), &generated, &conflicts, &memory));
            return new GeneratedSystem(
                BiddingSystemJson.LoadSystem(generated.Read()!)!,
                BiddingSystemJson.Read<GeneratorConflict[]>(conflicts.Read()!)!);
        }
    }
}
