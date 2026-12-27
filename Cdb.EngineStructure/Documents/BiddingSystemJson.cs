using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;

namespace Cdb.Engine.Documents;

/// <summary>
/// The one JSON dialect of a bidding system: seed files, the database, the client's import and export and the engine all speak it, and
/// it is what the API itself emits.
/// </summary>
/// <remarks>
/// <see cref="BiddingGoal"/> has no converter of its own, so the one registered here is what writes it by name. Numbers are still read.
/// </remarks>
public static class BiddingSystemJson {

    private static readonly JsonSerializerOptions Compact = CreateOptions(writeIndented: false);

    /// <summary>Same dialect, formatted for a file a human will read and a developer will commit.</summary>
    private static readonly JsonSerializerOptions Indented = CreateOptions(writeIndented: true);


    public static BiddingSystem? LoadSystem(string json) => Read<BiddingSystem>(json);


    public static string DumpSystem(BiddingSystem system, bool indented = false) {
        // The indented writer follows the host platform, so without this the same export would differ between Windows and Linux.
        return indented ? JsonSerializer.Serialize(system, Indented).ReplaceLineEndings("\n") : Write(system);
    }


    internal static T? Read<T>(string json) => JsonSerializer.Deserialize<T>(json, Compact);

    internal static string Write<T>(T document) => JsonSerializer.Serialize(document, Compact);


    private static JsonSerializerOptions CreateOptions(bool writeIndented) {
        return new JsonSerializerOptions(JsonSerializerDefaults.Web) {
            WriteIndented = writeIndented,
            DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
            Converters = { new JsonStringEnumConverter() },
            TypeInfoResolver = new DefaultJsonTypeInfoResolver { Modifiers = { SkipEmptyInterjections } }
        };
    }


    /// <summary>Only a handful of bids have interjections, so in every other one an empty list would be noise.</summary>
    private static void SkipEmptyInterjections(JsonTypeInfo typeInfo) {
        if (typeInfo.Type != typeof(BidNode)) {
            return;
        }

        var name = JsonNamingPolicy.CamelCase.ConvertName(nameof(BidNode.Interjections));
        typeInfo.Properties.Single(property => property.Name == name).ShouldSerialize = (_, value) => value is List<Bid> { Count: > 0 };
    }
}
