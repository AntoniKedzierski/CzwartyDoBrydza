//! Chooses the next call for one seat. C#: `Bidding/AI/Engine/BidEngine.cs`.

pub mod bot_auction;
pub mod branch;
pub mod evaluation;
pub mod replay;

pub use replay::Engine;

use crate::bidding::auction::Auction;
use crate::bidding::call::{Bid, MadeCall};
use crate::cards::Hand;
use crate::seats::Seat;
use crate::system::System;
use crate::system::tree::{NodeIndex, Step};
use branch::{Branch, Table, choose_together};

/// A call of the engine and why it was made. A natural one has no node.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Choice {
    pub bid: Bid,
    pub node: Option<NodeIndex>,
    pub explanation: Option<String>,
}

impl Choice {
    fn natural(bid: Bid, explanation: impl Into<String>) -> Choice {
        Choice {
            bid,
            node: None,
            explanation: Some(explanation.into()),
        }
    }

    fn pass(explanation: impl Into<String>) -> Choice {
        Choice::natural(Bid::PASS, explanation)
    }

    fn from_system(system: &System, index: NodeIndex) -> Choice {
        let node = system.node(index);
        Choice {
            bid: node.bid,
            node: Some(index),
            explanation: node.written.condition.clone(),
        }
    }
}

/// One seat for one deal. It remembers where the pair is in the tree between its calls.
pub struct SeatEngine<'a> {
    system: &'a System,
    hand: Hand,
    seat: Seat,
    branches: Vec<Branch>,
    own_calls: usize,

    /// The branches before the last choice, which changes them.
    undecided: Vec<Branch>,
    /// What the last `choose` answered, none when it failed.
    answer: Option<Bid>,
    own_calls_before: usize,
    /// Whether the branches end with partner's bid, so that what comes next in them is this seat's.
    answers_partner: bool,
}

impl<'a> SeatEngine<'a> {
    pub fn new(system: &'a System, hand: Hand, seat: Seat) -> SeatEngine<'a> {
        SeatEngine {
            system,
            hand,
            seat,
            branches: Vec::new(),
            own_calls: 0,
            undecided: Vec::new(),
            answer: None,
            own_calls_before: 0,
            answers_partner: false,
        }
    }

    pub fn branches(&self) -> &[Branch] {
        &self.branches
    }

    /// The next call. The error is the message C# throws with.
    pub fn choose(&mut self, auction: &Auction) -> Result<Choice, String> {
        self.answer = None;
        self.own_calls_before = self.own_calls;
        self.answers_partner = false;
        self.undecided.clone_from(&self.branches);

        let Some(choice) = self.select(auction)? else {
            self.answer = Some(Bid::PASS);
            return Ok(Choice::pass("Nie znaleziono żadnej pasującej odzywki w systemie ani naturalnie."));
        };
        if !auction.allows(choice.bid) {
            return Err("The engine selected an illegal bid.".to_string());
        }

        self.own_calls += 1;
        self.answer = Some(choice.bid);
        Ok(choice)
    }

    /// Tells the engine what its seat really said, after `choose` and before the call goes into the auction.
    pub fn observe(&mut self, made: Bid, auction: &Auction) {
        if self.answer == Some(made) {
            return;
        }

        self.own_calls = self.own_calls_before + usize::from(!made.is_pass());
        self.branches = self.follow(MadeCall {
            bid: made,
            interjection: auction.interjection(),
        });
    }

    fn follow(&mut self, made: MadeCall) -> Vec<Branch> {
        let undecided = std::mem::take(&mut self.undecided);
        if undecided.is_empty() {
            if made.bid.is_pass() {
                return Vec::new();
            }
            return self
                .system
                .sequence_heads(&[Step::Call(made)])
                .into_iter()
                .map(Branch::new)
                .collect();
        }

        if self.answers_partner {
            let in_system: Vec<_> = undecided.iter().flat_map(|branch| branch.after_own(self.system, made)).collect();
            if !in_system.is_empty() {
                return in_system;
            }
        }

        // A pass the system does not describe says nothing, so the pair stays where partner left it.
        if made.bid.is_pass() {
            undecided
        } else {
            undecided.iter().map(|branch| branch.left_with(made.bid)).collect()
        }
    }

    fn select(&mut self, auction: &Auction) -> Result<Option<Choice>, String> {
        if auction.last_submit().is_none() {
            return Ok(self.open(auction));
        }

        let Some(partner) = auction.last_call_of(self.seat.partner()) else {
            return self.without_partner(auction);
        };

        self.branches = if self.branches.is_empty() {
            self.system
                .sequence_heads(&[Step::Call(partner)])
                .into_iter()
                .map(Branch::new)
                .collect()
        } else {
            self.branches
                .iter()
                .flat_map(|branch| branch.after_partner(self.system, partner))
                .collect()
        };
        self.undecided.clone_from(&self.branches);
        self.answers_partner = true;

        let table = Table {
            system: self.system,
            auction,
            hand: self.hand,
            seat: self.seat,
        };
        let (branches, choice) = choose_together(std::mem::take(&mut self.branches), table)?;
        self.branches = branches;
        Ok(choice)
    }

    /// Partner has not bid yet or has just passed.
    fn without_partner(&mut self, auction: &Auction) -> Result<Option<Choice>, String> {
        let silent = |seat: Seat| auction.last_call_of(seat).is_none();
        if silent(self.seat.left_opponent()) && silent(self.seat.right_opponent()) {
            return Err("Invalid auction.".to_string());
        }

        if auction.pair_sequence(self.seat).len() > 1 {
            return Ok(Some(Choice::pass("Licytacja karna nie zaimplementowana.")));
        }
        if self.own_calls > 0 {
            return Ok(Some(Choice::pass("Nie wiadomo co zrobić.")));
        }
        Ok(self.open(auction).or_else(|| self.defend(auction)))
    }

    fn open(&mut self, auction: &Auction) -> Option<Choice> {
        let best = self.best_top(self.system.openings(), auction, |_| true)?;
        Some(self.start_with(best))
    }

    fn defend(&mut self, auction: &Auction) -> Option<Choice> {
        let interjection = auction.interjection();
        let best = self.best_top(self.system.defences(), auction, |node| self.system.node(node).accepts(interjection))?;
        if self.system.node(best).written.go_to_openings {
            // The openings have just been tried without success, so this always ends in a pass (Q16).
            return self.open(auction);
        }
        Some(self.start_with(best))
    }

    fn best_top(&self, tops: &[NodeIndex], auction: &Auction, wanted: impl Fn(NodeIndex) -> bool) -> Option<NodeIndex> {
        let possible = tops.iter().copied().filter(|&index| {
            let node = self.system.node(index);
            !node.written.is_disabled && wanted(index) && auction.allows(node.bid) && node.written.matches(self.hand)
        });

        possible.min_by(|&left, &right| {
            let (left, right) = (self.system.node(left), self.system.node(right));
            let rank = |written: &crate::system::json::BidNode| (written.priority, !written.is_preferred);
            rank(&left.written)
                .cmp(&rank(&right.written))
                .then_with(|| left.bid.compare(&right.bid))
        })
    }

    fn start_with(&mut self, index: NodeIndex) -> Choice {
        if self.branches.is_empty() {
            self.branches = vec![Branch::new(index)];
        }
        Choice::from_system(self.system, index)
    }
}

#[cfg(test)]
mod tests;
