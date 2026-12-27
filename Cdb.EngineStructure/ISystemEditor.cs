using System.Text.Json.Serialization;
using Cdb.Engine.Documents;

namespace Cdb.Engine;

/// <summary>What the engine does for the author of a system. It needs neither a host nor a loaded system, only the document.</summary>
public interface ISystemEditor {

    /// <summary>Contradictions inside the tree.</summary>
    /// <exception cref="EngineException"><see cref="EngineError.InvalidSystem"/> when a list of the document holds a null.</exception>
    IReadOnlyList<ValidationIssue> Validate(BiddingSystem system);

    /// <summary>
    /// Generates the tree from the new rules. Changes made by hand survive, unless the rules change the same bid. The document it was
    /// given is left as it is.
    /// </summary>
    /// <exception cref="EngineException"><see cref="EngineError.InvalidSystem"/> when a list of the document holds a null.</exception>
    GeneratedSystem Generate(BiddingSystem system, IReadOnlyList<SystemRule> rules);
}


/// <param name="Conflicts">Bids changed by hand that the new rules overwrote.</param>
public sealed record GeneratedSystem(BiddingSystem System, IReadOnlyList<GeneratorConflict> Conflicts);

public sealed record GeneratorConflict(Guid NodeId, string Path);


/// <param name="NodeId">The bid the issue belongs to, since several may share a path.</param>
/// <param name="ConventionContext">The conventions on the way to the bid.</param>
/// <param name="Repair">Set when the description is right and a range lacks what it says.</param>
/// <param name="ConditionRepair">The description as it should be, set when the ranges are right and it overstates them.</param>
public sealed record ValidationIssue(
    ValidationSeverity Severity,
    string Message,
    string Path,
    Guid? NodeId = null,
    string? ConventionContext = null,
    RangeRepair? Repair = null,
    string? ConditionRepair = null);

/// <summary>The one bound to write to settle an issue.</summary>
/// <param name="Field">The range as the document names it: <c>pointsRange</c>, <c>clubsCardRange</c> and so on.</param>
/// <param name="Bound"><c>lower</c> or <c>upper</c>.</param>
public sealed record RangeRepair(string Field, string Bound, int Value);

[JsonConverter(typeof(JsonStringEnumConverter<ValidationSeverity>))]
public enum ValidationSeverity {
    Info,
    Warning,
    Error
}
