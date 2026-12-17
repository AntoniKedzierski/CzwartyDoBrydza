using System.Text.Json.Serialization;

namespace Model.Enums;

/// <summary>
/// Which side of the practised sequence the human sits on. The other side of it is played by the partner bot. When a convention
/// is practised, <see cref="Opener"/> is the one who bids it and <see cref="Responder"/> the partner who has to answer it.
/// </summary>
[JsonConverter(typeof(JsonStringEnumConverter<PracticeRole>))]
public enum PracticeRole {
    Opener,
    Responder
}
