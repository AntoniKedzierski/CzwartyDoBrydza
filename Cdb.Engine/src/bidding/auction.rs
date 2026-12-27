//! The auction and the contract it ends in. C#: `Bidding/Auction.cs`, `Bidding/Contract.cs`.

use super::call::{Bid, BidColor, BidType, MadeCall};
use crate::error::{EngineError, ErrorKind};
use crate::scoring::Doubling;
use crate::seats::Seat;

/// The lowest level of a denomination in which nothing can be bid any more.
pub const NO_LEGAL_LEVEL: i32 = 8;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Contract {
    pub declarer: Seat,
    pub level: i32,
    pub color: BidColor,
    pub doubling: Doubling,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Auction {
    pub dealer: Seat,
    calls: Vec<Bid>,
}

impl Auction {
    pub fn new(dealer: Seat) -> Auction {
        Auction { dealer, calls: Vec::new() }
    }

    /// Plays the calls one by one and refuses the first that cannot be made.
    pub fn replay(dealer: Seat, calls: &[Bid]) -> Result<Auction, EngineError> {
        let mut auction = Auction::new(dealer);
        for (index, call) in calls.iter().enumerate() {
            auction.submit(*call).map_err(|reason| {
                let message = format!("Call {} of the auction, {call}, cannot be made: {reason}", index + 1);
                EngineError::new(ErrorKind::InvalidAuction, message)
            })?;
        }
        Ok(auction)
    }

    pub fn calls(&self) -> &[Bid] {
        &self.calls
    }

    pub fn bidder(&self, index: usize) -> Seat {
        self.dealer.plus(index)
    }

    /// The seat on turn.
    pub fn turn(&self) -> Seat {
        self.bidder(self.calls.len())
    }

    pub fn is_completed(&self) -> bool {
        self.calls.len() >= 4 && self.calls.iter().rev().take(3).all(|call| call.is_pass())
    }

    pub fn submit(&mut self, bid: Bid) -> Result<(), &'static str> {
        if self.is_completed() {
            return Err("Auction is already completed!");
        }
        if !self.allows(bid) {
            return Err("Illegal bid!");
        }
        self.calls.push(bid);
        Ok(())
    }

    /// The rule of the engine, looser than the one for people in `rules` (Q1, Q2).
    pub fn allows(&self, bid: Bid) -> bool {
        if bid.is_pass() {
            return true;
        }
        if bid.level > Some(7) {
            return false;
        }

        let Some((_, last)) = self.last_meaningful() else {
            return true;
        };
        if bid.kind == BidType::Double && last.is_submit() || bid.kind == BidType::Redouble && last.kind == BidType::Double {
            return true;
        }

        let Some((_, last_submit)) = self.last_submit() else {
            return false;
        };
        bid.level.is_some() && (bid.level > last_submit.level || bid.level == last_submit.level && bid.color > last.color)
    }

    pub fn lowest_level(&self, color: BidColor) -> i32 {
        match self.last_submit() {
            Some((
                _,
                Bid {
                    color: last,
                    level: Some(level),
                    ..
                },
            )) => level + i32::from(last >= color),
            _ => 1,
        }
    }

    pub fn last_submit(&self) -> Option<(usize, Bid)> {
        self.last(Bid::is_submit)
    }

    /// The last call that is not a pass.
    pub fn last_meaningful(&self) -> Option<(usize, Bid)> {
        self.last(|bid| !bid.is_pass())
    }

    pub fn first_submit(&self) -> Option<(usize, Bid)> {
        self.calls.iter().copied().enumerate().find(|(_, bid)| bid.is_submit())
    }

    fn last(&self, wanted: impl Fn(Bid) -> bool) -> Option<(usize, Bid)> {
        self.calls.iter().copied().enumerate().rev().find(|(_, bid)| wanted(*bid))
    }

    /// The opponents' call the seat on turn has to reckon with.
    pub fn interjection(&self) -> Option<Bid> {
        self.interjection_before(self.calls.len())
    }

    /// Passes are skipped. Seats alternate, so an odd distance means that an opponent made the call.
    fn interjection_before(&self, index: usize) -> Option<Bid> {
        let before = (0..index).rev().find(|&i| !self.calls[i].is_pass())?;
        ((index - before) % 2 == 1).then(|| self.calls[before])
    }

    /// The last call of a seat, none when it was a pass.
    pub fn last_call_of(&self, seat: Seat) -> Option<MadeCall> {
        let index = (0..self.calls.len()).rev().find(|&index| self.bidder(index) == seat)?;
        (!self.calls[index].is_pass()).then(|| self.made(index))
    }

    /// Everything the pair of a seat has said, without passes.
    pub fn pair_sequence(&self, seat: Seat) -> Vec<MadeCall> {
        let own = |&index: &usize| self.bidder(index).pair() == seat.pair() && !self.calls[index].is_pass();
        (0..self.calls.len()).filter(own).map(|index| self.made(index)).collect()
    }

    fn made(&self, index: usize) -> MadeCall {
        MadeCall {
            bid: self.calls[index],
            interjection: self.interjection_before(index),
        }
    }

    /// Whether the last meaningful call is a bid of the opponents.
    pub fn can_double(&self, seat: Seat) -> bool {
        self.last_meaningful()
            .is_some_and(|(index, bid)| bid.is_submit() && self.bidder(index).pair() != seat.pair())
    }

    pub fn at_game_level(&self) -> bool {
        self.last_submit().is_some_and(|(_, bid)| bid.makes_game())
    }

    /// None when nobody has bid. The declarer is the one of the pair who bid the color first.
    pub fn contract(&self) -> Option<Contract> {
        let (index, last) = self.last_submit()?;
        let (_, meaningful) = self.last_meaningful()?;
        let first = (0..=index).find(|&i| {
            let bid = self.calls[i];
            bid.is_submit() && bid.color == last.color && self.bidder(i).pair() == self.bidder(index).pair()
        })?;

        Some(Contract {
            declarer: self.bidder(first),
            level: last.level?,
            color: last.color,
            doubling: match meaningful.kind {
                BidType::Double => Doubling::Doubled,
                BidType::Redouble => Doubling::Redoubled,
                _ => Doubling::None,
            },
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::bidding::call::DENOMINATIONS;
    use crate::bidding::rules::LegalCalls;
    use crate::testing::{auction, call, calls, write};

    #[test]
    fn ends_after_three_passes() {
        let cases = [
            ("p p p", false),
            ("p p p p", true),
            ("1H p p", false),
            ("1H p p p", true),
            ("p 1H p p", false),
            ("1H X p p p", true),
        ];
        for (text, completed) in cases {
            assert_eq!(completed, auction(text).is_completed(), "{text}");
        }
    }

    #[test]
    fn refuses_a_call_after_the_end_and_an_insufficient_one() {
        let cases = [
            (
                "1H p p p 1S",
                "Call 5 of the auction, 1♠, cannot be made: Auction is already completed!",
            ),
            ("1H 1D", "Call 2 of the auction, 1♢, cannot be made: Illegal bid!"),
            ("1H 1H", "Call 2 of the auction, 1♡, cannot be made: Illegal bid!"),
            ("X 1C", "Call 2 of the auction, 1♣, cannot be made: Illegal bid!"),
        ];
        for (text, message) in cases {
            let error = Auction::replay(Seat::North, &calls(text)).unwrap_err();
            assert_eq!((ErrorKind::InvalidAuction, message), (error.kind, error.message.as_str()));
        }
    }

    #[test]
    fn lowest_legal_level() {
        let cases = [
            ("", BidColor::Clubs, 1),
            ("p p", BidColor::Clubs, 1),
            ("1H", BidColor::Diamonds, 2),
            ("1H", BidColor::Hearts, 2),
            ("1H", BidColor::Spades, 1),
            ("1H X", BidColor::Diamonds, 2),
            ("7H", BidColor::Hearts, NO_LEGAL_LEVEL),
            ("7H", BidColor::NoTrump, 7),
        ];
        for (text, color, expected) in cases {
            assert_eq!(expected, auction(text).lowest_level(color), "{text} {color:?}");
        }
    }

    #[test]
    fn interjection_is_the_last_call_of_an_opponent() {
        let cases = [
            ("", ""),
            ("1H", "1H"),
            ("1H p", ""),
            ("1H p p", "1H"),
            ("1H X p", ""),
            ("1H X", "X"),
            ("1H X XX", "XX"),
            ("1H 1S p p", "1S"),
        ];
        for (text, expected) in cases {
            assert_eq!(expected, auction(text).interjection().map(write).unwrap_or_default(), "{text}");
        }
    }

    #[test]
    fn pair_sequence_carries_interjections() {
        let sequence = auction("p 1C p 1H X 2H").pair_sequence(Seat::East);
        let written: Vec<_> = sequence
            .iter()
            .map(|made| (write(made.bid), made.interjection.map(write)))
            .collect();
        assert_eq!(
            vec![("1C".into(), None), ("1H".into(), None), ("2H".into(), Some("X".into()))],
            written
        );
    }

    #[test]
    fn last_call_reads_a_pass_as_nothing() {
        let auction = auction("1H p 2H p p");
        assert_eq!(None, auction.last_call_of(Seat::North));
        assert_eq!(None, auction.last_call_of(Seat::East));
        assert_eq!(Some(call("2H")), auction.last_call_of(Seat::South).map(|made| made.bid));
    }

    #[test]
    fn contract_and_declarer() {
        let cases = [
            ("p p p p", "Passed"),
            ("1H p 2H p 4H p p p", "North 4H"),
            ("1C p 1H p 2H p 4H p p p", "South 4H"),
            ("1C 1S X 2S p p X p p p", "East 2S X"),
            ("1NT X XX p p p", "North 1NT XX"),
            ("1H X 2H p p p", "North 2H"),
        ];
        for (text, expected) in cases {
            let written = auction(text).contract().map_or("Passed".to_string(), |contract| {
                let doubling = ["", " X", " XX"][contract.doubling as usize];
                format!(
                    "{} {}{doubling}",
                    contract.declarer.name(),
                    write(Bid::submit(contract.level, contract.color))
                )
            });
            assert_eq!(expected, written, "{text}");
        }
    }

    #[test]
    fn people_double_opponents_and_redouble_their_double() {
        let cases = [
            ("", false, false),
            ("1H", true, false),
            ("1H p", false, false),
            ("1H p p", true, false),
            ("1H X", false, true),
            ("1H X p", false, false),
            ("1H X p p", false, true),
            ("1H X XX", false, false),
        ];
        for (text, can_double, can_redouble) in cases {
            let legal = LegalCalls::of(&auction(text));
            assert_eq!((can_double, can_redouble), (legal.can_double, legal.can_redouble), "{text}");
        }
    }

    #[test]
    fn every_call_a_person_may_make_is_accepted_by_the_auction() {
        for text in ["", "1H", "1H X", "1H X XX", "1H p 3NT p", "7S"] {
            let auction = auction(text);
            let legal = LegalCalls::of(&auction);

            for (index, &color) in DENOMINATIONS.iter().enumerate() {
                for level in legal.lowest_level[index]..=7 {
                    assert!(auction.allows(Bid::submit(level, color)), "{text}: {level}{color:?}");
                }
            }
            assert!(!legal.can_double || auction.allows(Bid::DOUBLE));
            assert!(!legal.can_redouble || auction.allows(Bid::REDOUBLE));
        }
    }

    #[test]
    fn q01_after_a_double_any_suit_at_the_same_level_is_legal() {
        assert!(auction("1H X").allows(call("1C")));
    }

    #[test]
    fn q02_partner_can_be_doubled_and_redoubled() {
        for (text, made) in [("1H p", "X"), ("1H X p", "XX"), ("", "X"), ("", "XX")] {
            assert!(auction(text).allows(call(made)), "{text} {made}");
        }
    }

    #[test]
    fn q14_missing_level_equals_any_level_but_only_from_one_side() {
        let hearts = Bid { level: None, ..call("1H") };
        assert!(call("1H").accepts(hearts));
        assert!(!hearts.accepts(call("1H")));
    }

    #[test]
    fn a_copy_that_grows_leaves_the_auction_as_it_was() {
        let auction = Auction::replay(Seat::West, &calls("p")).unwrap();
        let mut longer = auction.clone();
        longer.submit(call("1H")).unwrap();

        assert_eq!((Seat::North, Seat::East), (auction.turn(), longer.turn()));
        assert_eq!((1, Seat::North), (auction.calls().len(), longer.bidder(1)));
    }

    #[test]
    fn q03_the_first_suit_of_the_auction_is_not_the_contract() {
        let auction = auction("1C p 1H p");
        assert_eq!(Some((0, call("1C"))), auction.first_submit());
        assert_eq!(Some((2, call("1H"))), auction.last_submit());
    }

    #[test]
    fn q05_lowest_bid_without_a_limit_can_go_past_the_seven_level() {
        let auction = auction("7H");
        assert!(!auction.allows(Bid::submit(auction.lowest_level(BidColor::Hearts), BidColor::Hearts)));
    }
}
