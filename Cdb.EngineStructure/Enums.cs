using System.Text.Json.Serialization;

namespace Cdb.Engine;

// The names are what the clients read in the JSON, the numbers are what crosses to a native engine. Neither may change.

[JsonConverter(typeof(JsonStringEnumConverter<CardColor>))]
public enum CardColor {
    Clubs = 0,
    Diamonds = 1,
    Hearts = 2,
    Spades = 3
}

[JsonConverter(typeof(JsonStringEnumConverter<CardValue>))]
public enum CardValue {
    Two = 0,
    Three = 1,
    Four = 2,
    Five = 3,
    Six = 4,
    Seven = 5,
    Eight = 6,
    Nine = 7,
    Ten = 8,
    Jack = 9,
    Queen = 10,
    King = 11,
    Ace = 12
}

[JsonConverter(typeof(JsonStringEnumConverter<PlayerPosition>))]
public enum PlayerPosition {
    North = 0,
    East = 1,
    South = 2,
    West = 3
}

[JsonConverter(typeof(JsonStringEnumConverter<BidType>))]
public enum BidType {
    Pass = 0,
    Submit = 1,
    Double = 2,
    Redouble = 3
}

[JsonConverter(typeof(JsonStringEnumConverter<BidColor>))]
public enum BidColor {
    NoColor = 0,
    Clubs = 1,
    Diamonds = 2,
    Hearts = 3,
    Spades = 4,
    NoTrump = 5
}

[JsonConverter(typeof(JsonStringEnumConverter<Pair>))]
public enum Pair {
    NorthSouth = 0,
    EastWest = 1
}

[JsonConverter(typeof(JsonStringEnumConverter<Vulnerability>))]
public enum Vulnerability {
    None = 0,
    NorthSouth = 1,
    EastWest = 2,
    Both = 3
}

/// <summary>Whether the practising seat makes the practised bid or answers it.</summary>
[JsonConverter(typeof(JsonStringEnumConverter<PracticeRole>))]
public enum PracticeRole {
    Opener = 0,
    Responder = 1
}

/// <summary>What a pair could most usefully have done differently in the auction.</summary>
[JsonConverter(typeof(JsonStringEnumConverter<BiddingMiss>))]
public enum BiddingMiss {
    None = 0,
    CouldHaveBid = 1,
    Overbid = 2,
    CouldHaveDoubled = 3,
    ShouldNotHaveDoubled = 4
}
