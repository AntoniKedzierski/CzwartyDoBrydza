using Cdb.Engine;

namespace Cdb.EngineTests.Legacy;

public class WorkQueueTests {

    private static readonly TimeSpan Patience = TimeSpan.FromSeconds(10);


    [Fact]
    public async Task Never_runs_more_jobs_than_it_has_workers() {
        using var queue = new WorkQueue(2, "test");
        using var bothBusy = new Barrier(2);
        var running = 0;
        var most = 0;

        var jobs = Enumerable.Range(0, 20).Select(number => queue.Run(() => {
            var now = Interlocked.Increment(ref running);
            InterlockedMax(ref most, now);

            // The first two meet here, which they only can when both workers work at the same time.
            if (number < 2) {
                Assert.True(bothBusy.SignalAndWait(Patience));
            }

            Thread.Sleep(5);
            Interlocked.Decrement(ref running);
            return number;
        }));

        Assert.Equal(Enumerable.Range(0, 20), await Task.WhenAll(jobs).WaitAsync(Patience));
        Assert.Equal(2, most);
    }


    [Fact]
    public async Task Serves_in_the_order_of_arrival() {
        using var queue = new WorkQueue(1, "test");
        var served = new List<int>();

        await Task.WhenAll(Enumerable.Range(0, 50).Select(number => queue.Run(() => {
            served.Add(number);
            return 0;
        }))).WaitAsync(Patience);

        Assert.Equal(Enumerable.Range(0, 50), served);
    }


    [Fact]
    public async Task Cancelled_job_is_dropped_from_the_queue_and_the_rest_goes_on() {
        using var queue = new WorkQueue(1, "test");
        using var gate = new ManualResetEventSlim();
        using var cancellation = new CancellationTokenSource();
        var ran = false;

        var blocking = queue.Run(() => gate.Wait(Patience));
        var cancelled = queue.Run(() => ran = true, cancellation.Token);
        var last = queue.Run(() => "last");

        cancellation.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => cancelled.WaitAsync(Patience));

        gate.Set();
        Assert.True(await blocking.WaitAsync(Patience));
        Assert.Equal("last", await last.WaitAsync(Patience));
        Assert.False(ran);
    }


    [Fact]
    public async Task Cancelling_a_running_job_frees_the_caller_but_not_the_worker() {
        using var queue = new WorkQueue(1, "test");
        using var started = new ManualResetEventSlim();
        using var gate = new ManualResetEventSlim();
        using var cancellation = new CancellationTokenSource();

        var running = queue.Run(() => {
            started.Set();
            return gate.Wait(Patience);
        }, cancellation.Token);
        var next = queue.Run(() => "next");

        Assert.True(started.Wait(Patience));
        cancellation.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => running.WaitAsync(Patience));
        Assert.False(next.IsCompleted);

        gate.Set();
        Assert.Equal("next", await next.WaitAsync(Patience));
    }


    [Fact]
    public async Task Failed_job_does_not_take_the_worker_with_it() {
        using var queue = new WorkQueue(1, "test");

        await Assert.ThrowsAsync<FormatException>(() => queue.Run<int>(() => throw new FormatException()).WaitAsync(Patience));
        Assert.Equal(1, await queue.Run(() => 1).WaitAsync(Patience));
    }


    [Fact]
    public async Task Dispose_finishes_the_running_job_and_fails_the_waiting_ones() {
        var queue = new WorkQueue(1, "test");
        using var started = new ManualResetEventSlim();
        using var gate = new ManualResetEventSlim();

        var running = queue.Run(() => {
            started.Set();
            return gate.Wait(Patience);
        });
        var waiting = queue.Run(() => true);

        Assert.True(started.Wait(Patience));
        var disposing = Task.Run(queue.Dispose);
        Assert.NotSame(disposing, await Task.WhenAny(disposing, Task.Delay(50)));

        gate.Set();
        await disposing.WaitAsync(Patience);
        Assert.True(await running.WaitAsync(Patience));
        await Assert.ThrowsAsync<ObjectDisposedException>(() => waiting.WaitAsync(Patience));
        await Assert.ThrowsAsync<ObjectDisposedException>(() => queue.Run(() => true));
    }


    private static void InterlockedMax(ref int target, int value) {
        int seen;
        while (value > (seen = Volatile.Read(ref target)) && Interlocked.CompareExchange(ref target, value, seen) != seen) { }
    }
}
