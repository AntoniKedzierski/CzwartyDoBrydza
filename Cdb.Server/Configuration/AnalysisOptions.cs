namespace Cdb.Server.Configuration;

/// <summary>How long solved deals are remembered. Shares its section with the options of the solver itself.</summary>
public class AnalysisOptions {

    public const string SectionName = "DoubleDummy";

    /// <summary>A table depends on the cards alone, so asking again about the same deal is free for this long.</summary>
    public int CacheMinutes { get; set; } = 60;

    public int CacheSize { get; set; } = 5000;
}
