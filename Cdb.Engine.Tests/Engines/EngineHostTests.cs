using Cdb.Engine;
using Model.Dealing;
using Model.DoubleDummy;

namespace Cdb.EngineTests.Engines;

/// <summary>These need the native library, which the repository carries for 64-bit Windows and Linux.</summary>
public abstract class EngineHostTests(Func<SolverOptions, IEngineHost> open) {

    [Fact]
    public async Task Solves_a_deal_whose_answer_is_plain_to_see() {
        using var host = open(new SolverOptions());
        var suits = Enumerable.Range(0, 4).Select(suit => new Hand(Enumerable.Range(suit * 13, 13).Select(Card.FromIndex))).ToArray();

        // North holds the clubs, East the diamonds, South the hearts and West the spades.
        var table = await host.SolveAsync(new Deal(PlayerPosition.North, suits[0], suits[1], suits[2], suits[3]));

        Assert.All([PlayerPosition.North, PlayerPosition.South], seat => Assert.Equal([13, 0, 13, 0, 0], TrickTable.Denominations.Select(color => table[seat, color])));
        Assert.All([PlayerPosition.East, PlayerPosition.West], seat => Assert.Equal([0, 13, 0, 13, 0], TrickTable.Denominations.Select(color => table[seat, color])));
    }


    [Fact]
    public async Task Deals_solved_side_by_side_get_the_tables_model_gives_them() {
        using var host = open(new SolverOptions { MaxConcurrency = 2 });
        using var solver = new DoubleDummySolver(new DoubleDummyOptions());
        var deals = DealGenerator.Generate(4, "host");

        var tables = await Task.WhenAll(deals.Select(deal => host.SolveAsync(deal.Hands.ToContract(deal.Dealer))));

        for (var index = 0; index < deals.Count; index++) {
            var expected = solver.Solve(deals[index].Hands).Entries().Select(entry => entry.Tricks);
            Assert.Equal(expected, from seat in Enum.GetValues<PlayerPosition>() from color in TrickTable.Denominations select tables[index][seat, color]);
        }
    }


    [Fact]
    public void Describes_the_loaded_library() {
        using var host = open(new SolverOptions());
        var status = host.DescribeSolver();

        Assert.True(status.Available, status.UnavailableReason);
        Assert.StartsWith("3.", status.Version);
        Assert.Equal(64, status.Bits);
    }


    [Fact]
    public async Task Switched_off_solver_says_so() {
        using var host = open(new SolverOptions { Enabled = false });
        var deal = DealGenerator.Generate(1, "host")[0];

        Assert.False(host.DescribeSolver().Available);
        var exception = await Assert.ThrowsAsync<EngineException>(() => host.SolveAsync(deal.Hands.ToContract(deal.Dealer)));
        Assert.Equal(EngineError.SolverUnavailable, exception.Error);
    }


    [Fact]
    public async Task Disposed_host_refuses_work() {
        var host = open(new SolverOptions());
        var deal = DealGenerator.Generate(1, "host")[0];
        host.Dispose();
        host.Dispose();

        await Assert.ThrowsAsync<ObjectDisposedException>(() => host.SolveAsync(deal.Hands.ToContract(deal.Dealer)));
    }
}
