//! First come, first served, on a fixed number of threads. C#: `Cdb.EngineLegacy/WorkQueue.cs`.

use std::collections::{BTreeMap, VecDeque};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome<T> {
    Finished(T),
    Panicked,
    Cancelled,
    /// The queue was closed before the job had its turn.
    Closed,
}

type Work<T> = Box<dyn FnOnce() -> T + Send>;
type Done<T> = Box<dyn FnOnce(Outcome<T>) + Send>;

pub struct WorkQueue<T> {
    shared: Arc<Shared<T>>,
    workers: Mutex<Vec<JoinHandle<()>>>,
}

struct Shared<T> {
    state: Mutex<State<T>>,
    changed: Condvar,
}

struct State<T> {
    waiting: VecDeque<(u64, Work<T>)>,
    /// Who to tell, of the jobs waiting and under way. Whoever takes an entry out makes the call.
    done: BTreeMap<u64, Done<T>>,
    last_ticket: u64,
    closed: bool,
}

impl<T: Send + 'static> WorkQueue<T> {
    pub fn new(workers: usize, name: &str) -> std::io::Result<WorkQueue<T>> {
        let state = State {
            waiting: VecDeque::new(),
            done: BTreeMap::new(),
            last_ticket: 0,
            closed: false,
        };
        let queue = WorkQueue {
            shared: Arc::new(Shared {
                state: Mutex::new(state),
                changed: Condvar::new(),
            }),
            workers: Mutex::default(),
        };

        for number in 1..=workers {
            let shared = queue.shared.clone();
            let worker = std::thread::Builder::new()
                .name(format!("{name} {number}"))
                .spawn(move || shared.work())?;
            queue.workers.lock().unwrap_or_else(PoisonError::into_inner).push(worker);
        }
        Ok(queue)
    }

    /// `done` is called exactly once, by a worker, by `cancel` or by `close`.
    pub fn run(&self, work: impl FnOnce() -> T + Send + 'static, done: impl FnOnce(Outcome<T>) + Send + 'static) -> u64 {
        let mut state = self.shared.lock();
        state.last_ticket += 1;
        let ticket = state.last_ticket;

        if state.closed {
            drop(state);
            done(Outcome::Closed);
            return ticket;
        }
        state.done.insert(ticket, Box::new(done));
        state.waiting.push_back((ticket, Box::new(work)));
        drop(state);

        self.shared.changed.notify_one();
        ticket
    }

    /// Frees the caller at once. Work under way goes on and its result is dropped.
    pub fn cancel(&self, ticket: u64) {
        let done = {
            let mut state = self.shared.lock();
            state.waiting.retain(|(waiting, _)| *waiting != ticket);
            state.done.remove(&ticket)
        };
        if let Some(done) = done {
            done(Outcome::Cancelled);
        }
    }
}

impl<T> WorkQueue<T> {
    /// Waits for the work under way, so it must not be called from it.
    pub fn close(&self) {
        let dropped: Vec<_> = {
            let mut state = self.shared.lock();
            state.closed = true;
            let waiting = std::mem::take(&mut state.waiting);
            waiting.iter().filter_map(|(ticket, _)| state.done.remove(ticket)).collect()
        };
        self.shared.changed.notify_all();
        for done in dropped {
            done(Outcome::Closed);
        }

        // Held while joining, so that a second call returns no earlier than the first.
        let mut workers = self.workers.lock().unwrap_or_else(PoisonError::into_inner);
        for worker in workers.drain(..) {
            let _ = worker.join();
        }
    }
}

impl<T> Drop for WorkQueue<T> {
    fn drop(&mut self) {
        self.close();
    }
}

impl<T> Shared<T> {
    fn lock(&self) -> MutexGuard<'_, State<T>> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn work(&self) {
        while let Some((ticket, work)) = self.next() {
            let outcome = catch_unwind(AssertUnwindSafe(work)).map_or(Outcome::Panicked, Outcome::Finished);
            let done = self.lock().done.remove(&ticket);
            if let Some(done) = done {
                // The next job must not pay for a caller that panics.
                let _ = catch_unwind(AssertUnwindSafe(|| done(outcome)));
            }
        }
    }

    /// Waits for a job. None once the queue is closed.
    fn next(&self) -> Option<(u64, Work<T>)> {
        let mut state = self.lock();
        loop {
            if state.closed {
                return None;
            }
            if let Some(job) = state.waiting.pop_front() {
                return Some(job);
            }
            state = self.changed.wait(state).unwrap_or_else(PoisonError::into_inner);
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Barrier;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
    use std::time::Duration;

    use super::*;

    const PATIENCE: Duration = Duration::from_secs(10);

    fn queue(workers: usize) -> WorkQueue<usize> {
        WorkQueue::new(workers, "test").unwrap()
    }

    fn run(queue: &WorkQueue<usize>, work: impl FnOnce() -> usize + Send + 'static) -> (u64, Receiver<Outcome<usize>>) {
        let (sender, receiver) = channel();
        let ticket = queue.run(work, move |outcome| sender.send(outcome).unwrap());
        (ticket, receiver)
    }

    /// A job that says when it starts and then waits to be let go.
    fn blocking(queue: &WorkQueue<usize>) -> (u64, Receiver<Outcome<usize>>, Sender<()>) {
        let (started, wait_for_start) = channel();
        let (let_go, gate) = channel();
        let (ticket, done) = run(queue, move || {
            started.send(()).unwrap();
            gate.recv_timeout(PATIENCE).unwrap();
            1
        });
        wait_for_start.recv_timeout(PATIENCE).unwrap();
        (ticket, done, let_go)
    }

    #[test]
    fn never_runs_more_jobs_than_it_has_workers() {
        let queue = queue(2);
        let (running, most) = (Arc::new(AtomicUsize::new(0)), Arc::new(AtomicUsize::new(0)));
        let both_busy = Arc::new(Barrier::new(2));

        let jobs: Vec<_> = (0..20)
            .map(|number| {
                let (running, most, both_busy) = (running.clone(), most.clone(), both_busy.clone());
                run(&queue, move || {
                    most.fetch_max(running.fetch_add(1, Ordering::SeqCst) + 1, Ordering::SeqCst);
                    // The first two meet here, which they only can when both workers work at the same time.
                    if number < 2 {
                        both_busy.wait();
                    }
                    std::thread::sleep(Duration::from_millis(5));
                    running.fetch_sub(1, Ordering::SeqCst);
                    number
                })
            })
            .collect();

        for (number, (_, done)) in jobs.iter().enumerate() {
            assert_eq!(Outcome::Finished(number), done.recv_timeout(PATIENCE).unwrap());
        }
        assert_eq!(2, most.load(Ordering::SeqCst));
    }

    #[test]
    fn serves_in_the_order_of_arrival() {
        let queue = queue(1);
        let served = Arc::new(Mutex::new(Vec::new()));
        for number in 0..50 {
            let served = served.clone();
            queue.run(move || number, move |_| served.lock().unwrap().push(number));
        }
        run(&queue, || 0).1.recv_timeout(PATIENCE).unwrap();
        assert_eq!((0..50).collect::<Vec<_>>(), *served.lock().unwrap());
    }

    #[test]
    fn cancelled_job_is_dropped_and_the_rest_goes_on() {
        let queue = queue(1);
        let (_, first, let_go) = blocking(&queue);
        let ran = Arc::new(AtomicUsize::new(0));
        let counter = ran.clone();
        let (ticket, cancelled) = run(&queue, move || counter.fetch_add(1, Ordering::SeqCst));
        let (_, last) = run(&queue, || 3);

        queue.cancel(ticket);
        assert_eq!(Outcome::Cancelled, cancelled.recv_timeout(PATIENCE).unwrap());

        let_go.send(()).unwrap();
        assert_eq!(Outcome::Finished(1), first.recv_timeout(PATIENCE).unwrap());
        assert_eq!(Outcome::Finished(3), last.recv_timeout(PATIENCE).unwrap());
        assert_eq!(0, ran.load(Ordering::SeqCst));
    }

    #[test]
    fn cancelling_a_running_job_frees_the_caller_but_not_the_worker() {
        let queue = queue(1);
        let (ticket, running, let_go) = blocking(&queue);
        let (_, next) = run(&queue, || 2);

        queue.cancel(ticket);
        assert_eq!(Outcome::Cancelled, running.recv_timeout(PATIENCE).unwrap());
        assert_eq!(Err(RecvTimeoutError::Timeout), next.recv_timeout(Duration::from_millis(50)));

        let_go.send(()).unwrap();
        assert_eq!(Outcome::Finished(2), next.recv_timeout(PATIENCE).unwrap());
        // Told once, and not again when the work was over.
        assert_eq!(Err(RecvTimeoutError::Disconnected), running.recv_timeout(PATIENCE));
    }

    #[test]
    fn failed_job_does_not_take_the_worker_with_it() {
        let queue = queue(1);
        assert_eq!(
            Outcome::Panicked,
            run(&queue, || panic!("on purpose")).1.recv_timeout(PATIENCE).unwrap()
        );
        assert_eq!(Outcome::Finished(1), run(&queue, || 1).1.recv_timeout(PATIENCE).unwrap());
    }

    #[test]
    fn closing_finishes_the_running_job_and_fails_the_waiting_ones() {
        let queue = Arc::new(queue(1));
        let (_, running, let_go) = blocking(&queue);
        let (_, waiting) = run(&queue, || 2);

        let closed = queue.clone();
        let closing = std::thread::spawn(move || closed.close());
        assert_eq!(Outcome::Closed, waiting.recv_timeout(PATIENCE).unwrap());
        assert!(!closing.is_finished());

        let_go.send(()).unwrap();
        closing.join().unwrap();
        assert_eq!(Outcome::Finished(1), running.try_recv().unwrap());
        assert_eq!(Outcome::Closed, run(&queue, || 3).1.recv_timeout(PATIENCE).unwrap());
    }
}
