using System.Collections.Concurrent;

namespace Cdb.Engine;

/// <summary>
/// First come, first served, on a fixed number of threads of its own: the work is long native calls, which would starve the
/// thread pool the server answers requests on.
/// </summary>
internal sealed class WorkQueue : IDisposable {

    private readonly BlockingCollection<Action> _jobs = [];
    private readonly Thread[] _workers;
    private volatile bool _disposed;


    public WorkQueue(int workers, string name) {
        _workers = [.. Enumerable.Range(1, workers).Select(number => new Thread(Work) { Name = $"{name} {number}", IsBackground = true })];

        foreach (var worker in _workers) {
            worker.Start();
        }
    }


    public Task<T> Run<T>(Func<T> work, CancellationToken cancellationToken = default) {
        var result = new TaskCompletionSource<T>(TaskCreationOptions.RunContinuationsAsynchronously);
        var cancellation = cancellationToken.Register(() => result.TrySetCanceled(cancellationToken));

        void Job() {
            try {
                if (_disposed) {
                    result.TrySetException(new ObjectDisposedException(nameof(WorkQueue)));
                }
                else if (!result.Task.IsCompleted) {
                    result.TrySetResult(work());
                }
            }
            catch (Exception exception) {
                result.TrySetException(exception);
            }
            finally {
                cancellation.Dispose();
            }
        }

        try {
            _jobs.Add(Job);
        }
        catch (InvalidOperationException) {
            cancellation.Dispose();
            throw new ObjectDisposedException(nameof(WorkQueue));
        }

        return result.Task;
    }


    /// <summary>Waits for the work under way. What was still queued fails with <see cref="ObjectDisposedException"/>.</summary>
    public void Dispose() {
        if (_disposed) {
            return;
        }

        _disposed = true;
        _jobs.CompleteAdding();

        foreach (var worker in _workers) {
            worker.Join();
        }

        _jobs.Dispose();
    }


    private void Work() {
        foreach (var job in _jobs.GetConsumingEnumerable()) {
            job();
        }
    }
}
