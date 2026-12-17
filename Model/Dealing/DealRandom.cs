namespace Model.Dealing;

/// <summary>
/// The one random generator every deal in the application comes from: Mulberry32 seeded with FNV-1a of a textual seed.
/// </summary>
/// <remarks>
/// Written out by hand rather than taken from <see cref="Random"/>, so the same seed gives the same cards on every platform the
/// engine runs on. The web client and the mobile app still deal with the very same algorithm, bit for bit.
/// </remarks>
public sealed class DealRandom {

    private uint _state;


    public DealRandom(uint seed) {
        _state = seed;
    }


    /// <summary>A named seed gives a reproducible sequence; without one the sequence is genuinely random.</summary>
    public static DealRandom FromSeed(string? seed) {
        return string.IsNullOrEmpty(seed) ? Unseeded() : new DealRandom(Hash(seed));
    }


    /// <summary>
    /// Generator for deal <paramref name="dealIndex"/> of a session, so a session with a named seed is reproducible deal by deal
    /// and any deal of it can be rebuilt on its own.
    /// </summary>
    public static DealRandom ForDeal(string? seed, int dealIndex) {
        return string.IsNullOrWhiteSpace(seed) ? Unseeded() : new DealRandom(Hash(seed.Trim()) ^ unchecked((uint)dealIndex));
    }


    /// <summary>A number in [0, 1).</summary>
    public double NextDouble() {
        unchecked {
            _state += 0x6d2b79f5;
            var t = (_state ^ (_state >> 15)) * (1 | _state);
            t = (t + (t ^ (t >> 7)) * (61 | t)) ^ t;
            return (t ^ (t >> 14)) / 4294967296.0;
        }
    }


    /// <summary>A number in [0, <paramref name="maxExclusive"/>).</summary>
    public int Next(int maxExclusive) {
        return (int)(NextDouble() * maxExclusive);
    }


    /// <summary>Fisher-Yates, so every permutation is equally likely.</summary>
    public void Shuffle<T>(IList<T> items) {
        for (var i = items.Count - 1; i > 0; i--) {
            var j = Next(i + 1);
            (items[i], items[j]) = (items[j], items[i]);
        }
    }


    /// <summary>FNV-1a over UTF-16 code units, which is what the clients hash too. String hashing in .NET is randomised per process.</summary>
    public static uint Hash(string text) {
        var hash = 0x811c9dc5u;

        foreach (var character in text) {
            hash = unchecked((hash ^ character) * 0x01000193u);
        }

        return hash;
    }


    private static DealRandom Unseeded() {
        return new DealRandom((uint)Random.Shared.NextInt64(0, 1L << 32));
    }
}
