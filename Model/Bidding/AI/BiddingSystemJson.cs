using Model.Bidding.Bids;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;

namespace Model.Bidding.AI;

/// <summary>
/// The one JSON dialect of a whole bidding system document: seed files, database blobs and the client's import and export all
/// speak it, and it is deliberately identical to what the API itself emits. Where the text goes is up to the caller.
/// </summary>
/// <remarks>
/// The converter is what makes it identical. <c>BidType</c> and <c>BidColor</c> carry their own string converter attribute, but
/// <c>BiddingGoal</c> does not, so bare web defaults would write it as a number and then fail to read the <c>"None"</c> that every
/// existing seed file contains. Registering the converter here covers every enum in the tree and still accepts numeric values,
/// so blobs written by the previous JSON-column store keep loading.
/// </remarks>
public static class BiddingSystemJson {

    private static readonly JsonSerializerOptions Compact = CreateOptions(writeIndented: false);

    /// <summary>Same dialect, formatted for a file a human will read and a developer will commit.</summary>
    private static readonly JsonSerializerOptions Indented = CreateOptions(writeIndented: true);


    public static BiddingSystem? LoadSystem(string json) {
        return JsonSerializer.Deserialize<BiddingSystem>(json, Compact);
    }


    public static string DumpSystem(BiddingSystem system, bool indented = false) {
        // The indented writer follows the host platform, so without this the same export would differ between Windows and Linux.
        return indented ? JsonSerializer.Serialize(system, Indented).ReplaceLineEndings("\n") : JsonSerializer.Serialize(system, Compact);
    }


    private static JsonSerializerOptions CreateOptions(bool writeIndented) {
        var options = new JsonSerializerOptions(JsonSerializerDefaults.Web) {
            WriteIndented = writeIndented,
            DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
        };

        options.Converters.Add(new JsonStringEnumConverter());
        options.TypeInfoResolver = new DefaultJsonTypeInfoResolver {
            Modifiers = { SkipEmptyInterjections }
        };
        return options;
    }


    /// <summary>
    /// An empty interjection list is left out: only a handful of bids have interjections, so in every other one it would be noise.
    /// Reading a node without the field keeps the empty list from the <see cref="BidNode.Interjections"/> initializer.
    /// </summary>
    private static void SkipEmptyInterjections(JsonTypeInfo typeInfo) {
        if (typeInfo.Type != typeof(BidNode)) {
            return;
        }

        var name = JsonNamingPolicy.CamelCase.ConvertName(nameof(BidNode.Interjections));
        var property = typeInfo.Properties.Single(property => property.Name == name);
        property.ShouldSerialize = (_, value) => value is List<Bid> { Count: > 0 };
    }
}
