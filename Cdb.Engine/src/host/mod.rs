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

#[cfg(test)]
mod tests {
    use std::sync::mpsc::channel;

    use super::*;
    use crate::bidding::call::{BidColor, DENOMINATIONS};
    use crate::dds::analysis::SolvedContract;
    use crate::dealing::generator::generate;
    use crate::scoring::Doubling;
    use crate::seats::Pair;
    use crate::testing::snapshot;

    fn written<T>(value: Option<T>, write: impl Fn(T) -> String) -> String {
        value.map_or("-".to_string(), write)
    }

    fn seat(contract: &SolvedContract) -> String {
        written(contract.declarer, |seat| seat.name()[..1].to_string())
    }

    fn describe(analysis: &DealAnalysis) -> String {
        let par = analysis.par.contracts.iter();
        let par: Vec<_> = par
            .map(|contract| format!("{} {} {contract}", &contract.pair.name()[..1], seat(contract)))
            .collect();
        let best = |pair: Pair| {
            written(analysis.best[pair as usize], |best| {
                format!("{} {} {best} {}", &pair.name()[..1], seat(&best), best.score)
            })
        };
        let played = written(analysis.played, |played| {
            format!("{} {} {} {}", &played.pair.name()[..1], seat(&played), played.tricks, played.score)
        });
        let difference = |pair: Pair| {
            written(analysis.differences[pair as usize], |difference| {
                format!("{} {}", difference.points, difference.reason.name())
            })
        };
        let down = analysis.down.as_flattened().iter();
        let down: Vec<_> = down.map(|down| written(*down, |down| down.to_string())).collect();

        let (ours, theirs) = (Pair::NorthSouth, Pair::EastWest);
        [
            analysis.par.score.to_string(),
            par.join(", "),
            best(ours),
            best(theirs),
            played,
            difference(ours),
            difference(theirs),
            down.join(" "),
        ]
        .join("|")
    }

    #[test]
    fn deals_solved_side_by_side_are_analysed_as_recorded() {
        let host = Host::open(SolverOptions {
            max_concurrency: 2,
            ..Default::default()
        })
        .unwrap();
        let deals = generate(4, Some("analysis"));
        let solved: Vec<_> = deals
            .iter()
            .map(|&deal| {
                let (sender, receiver) = channel();
                host.solve(deal, move |outcome| sender.send(outcome).unwrap());
                receiver
            })
            .collect();

        let contract = |declarer, level, color, doubling| {
            Some(Contract {
                declarer,
                level,
                color,
                doubling,
            })
        };
        let contracts = [
            None,
            contract(Seat::South, 4, BidColor::Spades, Doubling::None),
            contract(Seat::East, 3, BidColor::NoTrump, Doubling::Doubled),
            contract(Seat::West, 1, BidColor::Clubs, Doubling::Redoubled),
        ];

        let mut lines = Vec::new();
        for (index, (deal, receiver)) in deals.iter().zip(solved).enumerate() {
            let Outcome::Finished(Ok(table)) = receiver.recv().unwrap() else {
                panic!("Deal {index} was not solved.");
            };
            let tricks = Seat::ALL
                .iter()
                .flat_map(|&seat| DENOMINATIONS.map(|color| table.tricks(seat, color).to_string()));
            let tricks = tricks.collect::<Vec<_>>().join(" ");
            for &vulnerability in Vulnerability::ALL {
                for contract in &contracts {
                    let analysis = host.analyse(&table, deal.dealer, vulnerability, contract.as_ref()).unwrap();
                    lines.push(format!("{index}|{tricks}|{}|{}", vulnerability.name(), describe(&analysis)));
                }
            }
        }
        assert_eq!(snapshot("Analysis").lines().collect::<Vec<_>>(), lines);
    }
}
