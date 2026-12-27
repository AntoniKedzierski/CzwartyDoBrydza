//! Solving, par and what the library says about itself. C#: `DoubleDummySolver.cs`, `Dds/DdsMapping.cs`.

use std::sync::{Mutex, OnceLock, PoisonError};

use super::TrickTable;
use super::analysis::SolvedContract;
use super::native::{self, Context, Holdings};
use crate::bidding::call::{BidColor, DENOMINATIONS};
use crate::cards::CardColor;
use crate::dealing::generator::Deal;
use crate::error::{EngineError, ErrorKind};
use crate::seats::{Pair, Seat, Vulnerability};

#[derive(Clone, Copy, Debug)]
pub struct SolverOptions {
    pub enabled: bool,
    /// How many deals are solved at once. Zero leaves it to the machine: one or two.
    pub max_concurrency: usize,
    pub large_table: bool,
    /// What one solver starts with.
    pub table_mb: i32,
    /// What one solver may grow to.
    pub maximum_table_mb: i32,
}

impl Default for SolverOptions {
    fn default() -> Self {
        SolverOptions {
            enabled: true,
            max_concurrency: 0,
            large_table: false,
            table_mb: 32,
            maximum_table_mb: 128,
        }
    }
}

impl SolverOptions {
    pub fn concurrency(&self) -> usize {
        if self.max_concurrency > 0 {
            return self.max_concurrency;
        }
        let processors = std::thread::available_parallelism().map_or(1, usize::from);
        (processors / 2).clamp(1, 2)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Library {
    pub version: String,
    pub platform: &'static str,
    pub bits: i32,
    pub cores: i32,
    pub details: String,
}

/// Safe to use from many threads. Every call takes a context for itself, so there are as many as there were calls side by side.
pub struct Solver {
    options: SolverOptions,
    idle: Mutex<Vec<Context>>,
    /// Why nothing can be solved. Found out on the first question, by creating a context.
    problem: OnceLock<Option<&'static str>>,
}

/// The par score is from the side of north-south.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Par {
    pub score: i32,
    pub contracts: Vec<SolvedContract>,
}

impl Solver {
    pub fn new(options: SolverOptions) -> Solver {
        Solver {
            options,
            idle: Mutex::default(),
            problem: OnceLock::new(),
        }
    }

    pub fn describe(&self) -> Result<Library, EngineError> {
        self.check()?;
        let info = native::info();
        Ok(Library {
            version: native::text(&info.version),
            platform: match info.system {
                1 => "Windows",
                2 => "Cygwin",
                3 => "Linux",
                4 => "macOS",
                _ => "unknown platform",
            },
            bits: info.bits,
            cores: info.cores,
            details: native::text(&info.details),
        })
    }

    /// Takes from milliseconds to most of a second.
    pub fn solve(&self, deal: &Deal) -> Result<TrickTable, EngineError> {
        self.check()?;
        let idle = self.idle.lock().unwrap_or_else(PoisonError::into_inner).pop();
        let context = idle.or_else(|| self.create());
        let mut context = context.ok_or_else(|| failed("Could not create a DDS solver: the library refused to allocate memory."))?;

        let solved = context.solve(&holdings(deal)).map_err(failed);
        self.keep(context);

        let tricks = solved?;
        Ok(TrickTable(std::array::from_fn(|seat| {
            DENOMINATIONS.map(|color| tricks[denomination(color)][seat].clamp(0, 13) as u8)
        })))
    }

    pub fn par(&self, table: &TrickTable, dealer: Seat, vulnerability: Vulnerability) -> Result<Par, EngineError> {
        self.check()?;

        let mut tricks = native::Tricks::default();
        for color in DENOMINATIONS {
            tricks[denomination(color)] = std::array::from_fn(|seat| table.tricks(Seat::ALL[seat], color));
        }
        let vulnerable = match vulnerability {
            Vulnerability::None => 0,
            Vulnerability::Both => 1,
            Vulnerability::NorthSouth => 2,
            Vulnerability::EastWest => 3,
        };

        let par = native::par(&tricks, dealer as i32, vulnerable).map_err(failed)?;
        let count = par.count.clamp(0, par.contracts.len() as i32) as usize;
        let contracts = par.contracts[..count].iter().map(par_contract).collect::<Option<_>>();
        Ok(Par {
            score: par.score,
            contracts: contracts.ok_or_else(|| failed("DDS reported a contract that does not exist."))?,
        })
    }

    fn check(&self) -> Result<(), EngineError> {
        let problem = self.problem.get_or_init(|| {
            if !self.options.enabled {
                return Some("Double dummy analysis is switched off in the configuration.");
            }
            match self.create() {
                Some(context) => {
                    self.keep(context);
                    None
                }
                None => Some("The DDS solver could not allocate memory. Lower DoubleDummy:TranspositionTableMb."),
            }
        });
        problem.map_or(Ok(()), |reason| Err(EngineError::new(ErrorKind::SolverUnavailable, reason)))
    }

    fn create(&self) -> Option<Context> {
        Context::new(self.options.large_table, self.options.table_mb, self.options.maximum_table_mb)
    }

    fn keep(&self, context: Context) {
        self.idle.lock().unwrap_or_else(PoisonError::into_inner).push(context);
    }
}

fn failed(message: impl Into<String>) -> EngineError {
    EngineError::new(ErrorKind::SolverFailed, message)
}

fn holdings(deal: &Deal) -> Holdings {
    deal.hands.map(|hand| {
        std::array::from_fn(|suit| {
            let color = CardColor::ALL[3 - suit] as u32;
            ((hand.bits() >> (color * 13)) as u32 & 0x1FFF) << 2
        })
    })
}

/// The row of a denomination in a table of DDS.
fn denomination(color: BidColor) -> usize {
    color.suit().map_or(4, |suit| 3 - suit as usize)
}

fn par_contract(par: &native::ParContract) -> Option<SolvedContract> {
    let color = match par.denomination {
        0 => BidColor::NoTrump,
        suit @ 1..=4 => BidColor::ALL[5 - suit as usize],
        _ => return None,
    };
    let declarer = usize::try_from(par.seats).ok().and_then(|seat| Seat::ALL.get(seat).copied());
    let pair = match par.seats {
        4 => Pair::NorthSouth,
        5 => Pair::EastWest,
        _ => declarer?.pair(),
    };
    Some(SolvedContract {
        pair,
        declarer,
        level: par.level,
        color,
        tricks: par.level + 6 + par.over_tricks - par.under_tricks,
        score: 0,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::cards::Hand;
    use crate::dealing::generator::generate;

    #[test]
    fn solves_a_deal_whose_answer_is_plain_to_see() {
        // North holds the clubs, East the diamonds, South the hearts and West the spades.
        let hands = std::array::from_fn(|suit| Hand::from_cards((0..13).map(|value| (suit * 13 + value) as u8)));
        let table = Solver::new(SolverOptions::default())
            .solve(&Deal::new(Seat::North, hands).unwrap())
            .unwrap();

        let (minor, major) = ([13, 0, 13, 0, 0], [0, 13, 0, 13, 0]);
        assert_eq!(TrickTable([minor, major, minor, major]), table);
    }

    #[test]
    fn the_contexts_are_used_again() {
        let solver = Solver::new(SolverOptions::default());
        let deals = generate(3, Some("solver"));
        let tables: Vec<_> = deals.iter().map(|deal| solver.solve(deal).unwrap()).collect();

        assert_eq!(1, solver.idle.lock().unwrap().len());
        assert_eq!(tables[0], Solver::new(SolverOptions::default()).solve(&deals[0]).unwrap());
    }

    #[test]
    fn describes_the_library() {
        let library = Solver::new(SolverOptions::default()).describe().unwrap();
        assert_eq!(("3.1.1", 64), (library.version.as_str(), library.bits));
    }

    #[test]
    fn switched_off_solver_says_so() {
        let solver = Solver::new(SolverOptions {
            enabled: false,
            ..Default::default()
        });
        assert_eq!(ErrorKind::SolverUnavailable, solver.describe().unwrap_err().kind);
        assert_eq!(ErrorKind::SolverUnavailable, solver.solve(&generate(1, None)[0]).unwrap_err().kind);
    }
}
