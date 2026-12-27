//! Double dummy: the solver and what follows from its tables. C#: `DoubleDummy/`.

pub mod analysis;
mod native;
pub mod solver;

use crate::bidding::call::{BidColor, DENOMINATIONS};
use crate::seats::{Pair, Seat};

/// Tricks each seat takes as declarer. The denominations go from clubs to no trump.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TrickTable(pub [[u8; 5]; 4]);

impl TrickTable {
    /// Zero for `NoColor`, which nobody can play.
    pub fn tricks(&self, declarer: Seat, color: BidColor) -> i32 {
        let column = DENOMINATIONS.iter().position(|&denomination| denomination == color);
        column.map_or(0, |column| self.0[declarer as usize][column].into())
    }

    /// The seat of the pair that should declare, the first one when it does not matter, and its tricks.
    pub fn better_seat(&self, pair: Pair, color: BidColor) -> (Seat, i32) {
        let [first, second] = pair.seats().map(|seat| (seat, self.tricks(seat, color)));
        if second.1 > first.1 { second } else { first }
    }
}
