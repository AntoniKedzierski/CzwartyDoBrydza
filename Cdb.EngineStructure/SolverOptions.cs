namespace Cdb.Engine;

public sealed record SolverOptions {

    public bool Enabled { get; init; } = true;

    /// <summary>How many solvers there are, and so how many deals are solved at once. Zero leaves it to the machine: one or two.</summary>
    public int MaxConcurrency { get; init; }

    public bool LargeTranspositionTable { get; init; }

    /// <summary>What one solver starts with.</summary>
    public int TranspositionTableMb { get; init; } = 32;

    /// <summary>What one solver may grow to.</summary>
    public int MaximumTranspositionTableMb { get; init; } = 128;
}

/// <summary>What the loaded library says about itself, or why there is none.</summary>
public sealed record SolverStatus(bool Available, string? UnavailableReason, string? Version = null, string? Platform = null, int? Bits = null, int? Cores = null, string? Details = null);
