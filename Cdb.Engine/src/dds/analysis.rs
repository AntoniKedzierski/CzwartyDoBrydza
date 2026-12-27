//! What a deal was worth, read off its trick table. C#: `DoubleDummy/DoubleDummyAnalysis.cs`.

use std::fmt;

use super::TrickTable;
use super::solver::Par;
use crate::bidding::auction::Contract;
use crate::bidding::call::{Bid, BidColor, DENOMINATIONS};
use crate::numbered::numbered;
use crate::scoring::{Doubling, score};
use crate::seats::{Pair, Seat, Vulnerability};

const MAX_LEVEL: i32 = 7;
const BOOK: i32 = 6;

numbered!(BiddingMiss {
    None,
    CouldHaveBid,
    Overbid,
    CouldHaveDoubled,
    ShouldNotHaveDoubled
});

/// A contract with the tricks it takes. Written as `4♠`, `5♢ -2`, `3NT +1`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SolvedContract {
    /// The side that plays it.
    pub pair: Pair,
    /// None when either hand of the pair will do.
    pub declarer: Option<Seat>,
    pub level: i32,
    pub color: BidColor,
    pub tricks: i32,
    pub score: i32,
}

/// What the auction cost a pair, and what it could most usefully have done instead.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BiddingDifference {
    pub points: i32,
    pub reason: BiddingMiss,
}

/// The pairs of values have north-south first.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DealAnalysis {
    pub par: Par,
    /// Scored for the pair it is the best of. A contract of the opponents means that defending is the best the pair can do.
    pub best: [Option<SolvedContract>; 2],
    /// The contract of the auction, scored for the declaring side.
    pub played: Option<SolvedContract>,
    pub differences: [Option<BiddingDifference>; 2],
    /// For the side that defended: undertricks of taking the contract away as cheaply as it can, in the order of a trick table.
    pub down: [[Option<i32>; 5]; 4],
}

impl SolvedContract {
    pub fn goes_down(&self) -> bool {
        self.tricks < self.level + BOOK
    }

    fn outranks(&self, other: (i32, BidColor)) -> bool {
        (self.level, self.color) > other
    }
}

impl fmt::Display for SolvedContract {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        write!(formatter, "{}", Bid::submit(self.level, self.color))?;
        match self.tricks - self.level - BOOK {
            0 => Ok(()),
            difference => write!(formatter, " {difference:+}"),
        }
    }
}

impl DealAnalysis {
    pub fn new(table: &TrickTable, vulnerability: Vulnerability, par: Par, contract: Option<&Contract>) -> DealAnalysis {
        let board = Board { table, vulnerability };
        DealAnalysis {
            par,
            best: [Pair::NorthSouth, Pair::EastWest].map(|pair| board.best(pair)),
            played: contract.map(|contract| board.played(contract)),
            differences: [Pair::NorthSouth, Pair::EastWest].map(|pair| board.difference(pair, contract?)),
            down: std::array::from_fn(|seat| DENOMINATIONS.map(|color| board.down(Seat::ALL[seat], color, contract?))),
        }
    }
}

struct Board<'a> {
    table: &'a TrickTable,
    vulnerability: Vulnerability,
}

impl Board<'_> {
    fn solved(&self, declarer: Seat, level: i32, color: BidColor, doubling: Doubling) -> SolvedContract {
        let pair = declarer.pair();
        let tricks = self.table.tricks(declarer, color);
        let contract = Contract {
            declarer,
            level,
            color,
            doubling,
        };
        SolvedContract {
            pair,
            declarer: Some(declarer),
            level,
            color,
            tricks,
            score: score(&contract, tricks, self.vulnerability.includes(pair)),
        }
    }

    fn played(&self, contract: &Contract) -> SolvedContract {
        self.solved(contract.declarer, contract.level, contract.color, contract.doubling)
    }

    /// The least bad thing that can happen to this pair: making something, a cheap sacrifice, or defending.
    fn best(&self, pair: Pair) -> Option<SolvedContract> {
        let mine = self.best_making(pair);
        let Some(theirs) = self.best_making(pair.opponents()) else {
            return mine;
        };

        // A contract below the one the other side is going to buy is never played, however good.
        let mine = mine.filter(|mine| mine.outranks((theirs.level, theirs.color)));
        mine.or_else(|| self.cheapest_sacrifice(pair, &theirs))
            .or_else(|| Some(self.defend(&theirs)))
    }

    /// The opponents are credited with exactly what they bid. A defender did not choose to be there to stop the overtricks.
    fn defend(&self, theirs: &SolvedContract) -> SolvedContract {
        let tricks = theirs.level + BOOK;
        let exactly = Contract {
            declarer: theirs.declarer.unwrap_or(theirs.pair.seats()[0]),
            level: theirs.level,
            color: theirs.color,
            doubling: Doubling::None,
        };
        SolvedContract {
            tricks,
            score: -score(&exactly, tricks, self.vulnerability.includes(theirs.pair)),
            ..*theirs
        }
    }

    fn best_making(&self, pair: Pair) -> Option<SolvedContract> {
        let makes = DENOMINATIONS.into_iter().filter_map(|color| {
            let (seat, tricks) = self.table.better_seat(pair, color);
            (tricks > BOOK).then(|| self.solved(seat, tricks - BOOK, color, Doubling::None))
        });
        most_profitable(makes)
    }

    /// The cheapest contract over that of the opponents, doubled, when it costs less than defending.
    fn cheapest_sacrifice(&self, pair: Pair, theirs: &SolvedContract) -> Option<SolvedContract> {
        let bids = (theirs.level..=MAX_LEVEL).flat_map(|level| DENOMINATIONS.map(|color| (level, color)));
        let over = bids.filter(|&bid| bid > (theirs.level, theirs.color));
        let doubled = over.map(|(level, color)| self.solved(self.table.better_seat(pair, color).0, level, color, Doubling::Doubled));
        most_profitable(doubled.filter(|contract| contract.score > -theirs.score))
    }

    /// Only alternatives the pair really had count.
    fn difference(&self, pair: Pair, contract: &Contract) -> Option<BiddingDifference> {
        let played = self.played(contract);
        let best = self.best(pair);

        if played.pair == pair {
            let reason = if played.goes_down() {
                BiddingMiss::Overbid
            } else {
                BiddingMiss::CouldHaveBid
            };
            let points = played.score - best?.score;
            return (points != 0).then_some(BiddingDifference { points, reason });
        }

        let conceded = |doubling| -self.solved(contract.declarer, contract.level, contract.color, doubling).score;
        let could_have_bid = best.filter(|best| best.pair == pair && best.outranks((contract.level, contract.color)));
        let options = [
            Some((-played.score, BiddingMiss::None)),
            could_have_bid.map(|best| (best.score, BiddingMiss::CouldHaveBid)),
            match (contract.doubling, played.goes_down()) {
                (Doubling::None, true) => Some((conceded(Doubling::Doubled), BiddingMiss::CouldHaveDoubled)),
                (Doubling::Doubled | Doubling::Redoubled, false) => Some((conceded(Doubling::None), BiddingMiss::ShouldNotHaveDoubled)),
                _ => None,
            },
        ];

        // The first of equals, so nothing is said about an auction that could not have gone better.
        let better = options
            .into_iter()
            .flatten()
            .reduce(|best, option| if option.0 > best.0 { option } else { best });
        let (score, reason) = better.filter(|(_, reason)| *reason != BiddingMiss::None)?;
        Some(BiddingDifference {
            points: -played.score - score,
            reason,
        })
    }

    fn down(&self, seat: Seat, color: BidColor, contract: &Contract) -> Option<i32> {
        if seat.pair() == contract.declarer.pair() {
            return None;
        }
        let level = if color > contract.color {
            contract.level
        } else {
            contract.level + 1
        };
        (level <= MAX_LEVEL).then(|| (level + BOOK - self.table.tricks(seat, color)).max(0))
    }
}

/// On a tie the lower contract, then the first one.
fn most_profitable(contracts: impl Iterator<Item = SolvedContract>) -> Option<SolvedContract> {
    contracts.reduce(|best, contract| {
        let better = contract.score > best.score || contract.score == best.score && contract.level < best.level;
        if better { contract } else { best }
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dds::solver::{Solver, SolverOptions};

    const PASSED_OUT: Par = Par {
        score: 0,
        contracts: Vec::new(),
    };

    /// North-south make four spades, east-west have eight tricks in hearts and nothing else.
    const SPADES: TrickTable = TrickTable([[6, 6, 5, 10, 8], [6, 6, 8, 3, 4], [6, 6, 5, 10, 8], [6, 6, 8, 3, 4]]);

    fn contract(declarer: Seat, level: i32, color: BidColor, doubling: Doubling) -> Contract {
        Contract {
            declarer,
            level,
            color,
            doubling,
        }
    }

    fn analyse(contract: Contract) -> DealAnalysis {
        DealAnalysis::new(&SPADES, Vulnerability::NorthSouth, PASSED_OUT, Some(&contract))
    }

    #[test]
    fn a_cheap_sacrifice_is_the_best_of_the_weaker_side() {
        let analysis = DealAnalysis::new(&SPADES, Vulnerability::NorthSouth, PASSED_OUT, None);
        let [ours, theirs] = analysis.best.map(|best| best.unwrap());

        assert_eq!(("4♠", 620), (ours.to_string().as_str(), ours.score));
        assert_eq!(("5♡ -3", -500), (theirs.to_string().as_str(), theirs.score));
        assert_eq!((None, [None, None]), (analysis.played, analysis.differences));
    }

    #[test]
    fn defending_is_the_best_when_every_sacrifice_costs_more() {
        let analysis = DealAnalysis::new(&SPADES, Vulnerability::EastWest, PASSED_OUT, None);
        let theirs = analysis.best[1].unwrap();
        assert_eq!((Pair::NorthSouth, -420), (theirs.pair, theirs.score));
    }

    #[test]
    fn says_what_the_auction_cost() {
        let cases = [
            (
                (Seat::North, 4, BidColor::Spades, Doubling::None),
                None,
                Some((-120, BiddingMiss::CouldHaveBid)),
            ),
            (
                (Seat::North, 2, BidColor::Spades, Doubling::None),
                Some((-450, BiddingMiss::CouldHaveBid)),
                None,
            ),
            (
                (Seat::North, 5, BidColor::Spades, Doubling::None),
                Some((-720, BiddingMiss::Overbid)),
                Some((-100, BiddingMiss::CouldHaveDoubled)),
            ),
            (
                (Seat::East, 3, BidColor::Hearts, Doubling::None),
                Some((-570, BiddingMiss::CouldHaveBid)),
                Some((450, BiddingMiss::Overbid)),
            ),
        ];
        for ((seat, level, color, doubling), north_south, east_west) in cases {
            let analysis = analyse(contract(seat, level, color, doubling));
            let expected = [north_south, east_west].map(|pair| pair.map(|(points, reason)| BiddingDifference { points, reason }));
            assert_eq!(expected, analysis.differences, "{level}{}", color.name());
        }
    }

    #[test]
    fn cells_tell_the_defenders_the_price_of_taking_the_contract_away() {
        let down = analyse(contract(Seat::North, 4, BidColor::Spades, Doubling::None)).down;
        assert_eq!([None; 5], down[0]);
        assert_eq!([Some(5), Some(5), Some(3), Some(8), Some(6)], down[1]);
    }

    #[test]
    fn par_is_the_game_or_the_sacrifice_against_it() {
        let solver = Solver::new(SolverOptions::default());
        let par = |vulnerability| {
            let par = solver.par(&SPADES, Seat::North, vulnerability).unwrap();
            (par.score, par.contracts.iter().map(SolvedContract::to_string).collect::<Vec<_>>())
        };
        assert_eq!((420, vec!["4♠".to_string()]), par(Vulnerability::EastWest));
        assert_eq!((500, vec!["5♡ -3".to_string()]), par(Vulnerability::NorthSouth));
    }
}
