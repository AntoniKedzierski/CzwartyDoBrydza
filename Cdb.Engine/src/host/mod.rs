//! One per process: the solver and the queue in front of it. C#: `Cdb.EngineLegacy/EngineHost.cs`.

pub mod queue;

use std::sync::Arc;

use crate::bidding::auction::Contract;
use crate::dds::TrickTable;
use crate::dds::analysis::DealAnalysis;
use crate::dds::solver::{Library, Solver, SolverOptions};
use crate::dealing::generator::Deal;
use crate::error::{EngineError, ErrorKind};
use crate::seats::{Seat, Vulnerability};
use queue::{Outcome, WorkQueue};

pub type Solved = Outcome<Result<TrickTable, EngineError>>;

pub struct Host {
    solver: Arc<Solver>,
    queue: WorkQueue<Result<TrickTable, EngineError>>,
}

impl Host {
    pub fn open(options: SolverOptions) -> Result<Host, EngineError> {
        let queue = WorkQueue::new(options.concurrency(), "DDS");
        Ok(Host {
            solver: Arc::new(Solver::new(options)),
            queue: queue
                .map_err(|error| EngineError::new(ErrorKind::SolverUnavailable, format!("No thread to solve deals on: {error}")))?,
        })
    }

    /// The error is the reason why nothing can be solved.
    pub fn describe_solver(&self) -> Result<Library, EngineError> {
        self.solver.describe()
    }

    /// Returns at once with a ticket for `cancel`. `solved` is called exactly once.
    pub fn solve(&self, deal: Deal, solved: impl FnOnce(Solved) + Send + 'static) -> u64 {
        let solver = self.solver.clone();
        self.queue.run(move || solver.solve(&deal), solved)
    }

    /// A deal nobody waits for any more is not solved. One under way is finished and its table thrown away.
    pub fn cancel(&self, ticket: u64) {
        self.queue.cancel(ticket);
    }

    /// Par and everything that follows from the table. Without a contract there is nothing to compare the auction with.
    pub fn analyse(
        &self,
        table: &TrickTable,
        dealer: Seat,
        vulnerability: Vulnerability,
        contract: Option<&Contract>,
    ) -> Result<DealAnalysis, EngineError> {
        let par = self.solver.par(table, dealer, vulnerability)?;
        Ok(DealAnalysis::new(table, vulnerability, par, contract))
    }

    /// Waits for the deals being solved. The waiting ones end with `Outcome::Closed`. Must not be called from `solved`.
    pub fn close(&self) {
        self.queue.close();
    }
}
