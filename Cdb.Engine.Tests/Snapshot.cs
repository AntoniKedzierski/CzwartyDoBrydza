using System.Runtime.CompilerServices;

namespace Cdb.EngineTests;

/// <summary>Recorded output in <c>Snapshots/</c>. Running the tests once with <c>UPDATE_SNAPSHOTS=1</c> records it again.</summary>
public static class Snapshot {

    /// <summary>Compares line by line and shows the first line that differs, with whatever <paramref name="context"/> adds to it.</summary>
    public static void Matches(string name, IReadOnlyList<string> actual, Func<int, string>? context = null) {
        var path = PathOf(name);

        if (Environment.GetEnvironmentVariable("UPDATE_SNAPSHOTS") == "1") {
            File.WriteAllText(path, string.Concat(actual.Select(line => line + "\n")));
            return;
        }

        var expected = File.ReadAllLines(path);
        var changed = Enumerable.Range(0, Math.Min(expected.Length, actual.Count)).Where(index => expected[index] != actual[index]).ToList();

        if (changed.Count > 0) {
            var first = changed[0];
            Assert.Fail($"{name}: {changed.Count} of {expected.Length} lines changed. The first is line {first + 1}:\n{context?.Invoke(first)}\nwas {expected[first]}\nis  {actual[first]}");
        }

        Assert.Equal(expected.Length, actual.Count);
    }


    private static string PathOf(string name, [CallerFilePath] string source = "") {
        return Path.Combine(Path.GetDirectoryName(source)!, "Snapshots", $"{name}.txt");
    }
}
