//! The stateless engine: everything it needs is in the hand and the auction it is given. C#: `Cdb.EngineLegacy/BiddingEngine.cs`.

use std::sync::Arc;

use uuid::Uuid;

use super::bot_auction::{self, MAX_CALLS, TOO_LONG};
use super::{Choice, SeatEngine};
use crate::bidding::auction::{Auction, Contract};
use crate::bidding::call::Bid;
use crate::bidding::explain::{CallMeaning, explain};
use crate::cards::{Card, Hand};
use crate::dealing::generator::Deal;
use crate::dealing::request::{self, PracticeDeal, PracticeRequest};
use crate::error::{EngineError, ErrorKind};
use crate::lead;
use crate::seats::Seat;
use crate::system::System;

/// Bids with one system. Cheap to create, and it remembers nothing between calls.
#[derive(Clone)]
pub struct Engine {
    system: Arc<System>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CallDecision {
    pub call: Bid,
    /// The bid of the system this is, none for a natural one.
    pub node_id: Option<Uuid>,
    pub convention: Option<String>,
    pub explanation: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BiddingResult {
    pub calls: Vec<CallDecision>,
    pub contract: Option<Contract>,
    pub error: Option<String>,
}

/// A bid that cannot be true of the hand behind it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CallWarning {
    /// What the system says it shows, none when the system does not have it there.
    pub promised: Option<String>,
    pub suggested: Option<CallDecision>,
}

impl Engine {
    pub fn new(system: Arc<System>) -> Engine {
        Engine { system }
    }

    pub fn system(&self) -> &Arc<System> {
        &self.system
    }

    /// What the seat on turn should say holding this hand.
    pub fn next_call(&self, hand: Hand, dealer: Seat, calls: &[Bid]) -> Result<CallDecision, EngineError> {
        let auction = Auction::replay(dealer, calls)?;
        if auction.is_completed() {
            return Err(EngineError::new(ErrorKind::InvalidAuction, "The auction is already over."));
        }
        if calls.len() >= MAX_CALLS {
            return Err(EngineError::new(ErrorKind::BiddingFailed, TOO_LONG));
        }

        let choice = self.choose_after(hand, &auction);
        choice
            .map(|choice| self.decision(choice))
            .map_err(|message| EngineError::new(ErrorKind::BiddingFailed, message))
    }

    /// The engine is asked at every earlier turn of its seat, since that is how it moves along the tree, and then told what was
    /// really said.
    fn choose_after(&self, hand: Hand, auction: &Auction) -> Result<Choice, String> {
        let seat = auction.turn();
        let mut engine = SeatEngine::new(&self.system, hand, seat);
        let mut so_far = Auction::new(auction.dealer);

        for &made in auction.calls() {
            if so_far.turn() == seat {
                // It may have no answer. Someone sat there who did, and the engine takes it from there.
                let _ = engine.choose(&so_far);
                engine.observe(made, &so_far);
            }
            so_far.submit(made)?;
        }
        engine.choose(&so_far)
    }

    pub fn bid_out(&self, deal: &Deal) -> BiddingResult {
        let result = bot_auction::run(&self.system, deal);
        BiddingResult {
            calls: result.choices.into_iter().map(|choice| self.decision(choice)).collect(),
            contract: result.contract,
            error: result.error,
        }
    }

    /// What the last call of the auction means.
    pub fn explain(&self, dealer: Seat, calls: &[Bid]) -> Result<CallMeaning, EngineError> {
        let auction = Auction::replay(dealer, calls)?;
        explain(&self.system, &auction).map(|(meaning, _)| meaning).ok_or_else(nothing_said)
    }

    /// Whether the last call was wrong for the hand it was made with. Only bids are judged, none is no objection.
    pub fn check(&self, hand: Hand, dealer: Seat, calls: &[Bid]) -> Result<Option<CallWarning>, EngineError> {
        let auction = Auction::replay(dealer, calls)?;
        let (meaning, nodes) = explain(&self.system, &auction).ok_or_else(nothing_said)?;
        let Some((&made, before)) = calls.split_last() else {
            return Err(nothing_said());
        };
        if !made.is_submit() || nodes.iter().any(|&node| self.system.node(node).written.matches(hand)) {
            return Ok(None);
        }

        let suggested = match self.next_call(hand, dealer, before) {
            Ok(decision) => Some(decision),
            Err(error) if error.kind == ErrorKind::BiddingFailed => None,
            Err(error) => return Err(error),
        };
        if suggested.as_ref().is_some_and(|decision| decision.call == made) {
            return Ok(None);
        }
        Ok(Some(CallWarning {
            promised: meaning.from_system.then_some(meaning.explanation),
            suggested,
        }))
    }

    /// What the left opponent of the declarer leads from this hand. The auction has to be over.
    pub fn opening_lead(&self, hand: Hand, dealer: Seat, calls: &[Bid]) -> Result<Card, EngineError> {
        lead::opening_lead(&self.system, hand, &Auction::replay(dealer, calls)?)
    }

    /// None when no such deal turned up. Searching for a convention may take seconds.
    pub fn deal_for_practice(&self, request: &PracticeRequest) -> Result<Option<PracticeDeal>, EngineError> {
        request::deal(&self.system, request)
    }

    fn decision(&self, choice: Choice) -> CallDecision {
        let node = choice.node.map(|index| &self.system.node(index).written);
        CallDecision {
            call: choice.bid,
            node_id: node.map(|node| node.node_id),
            convention: node.and_then(|node| node.convention.clone()).filter(|name| !name.trim().is_empty()),
            explanation: choice.explanation,
        }
    }
}

fn nothing_said() -> EngineError {
    EngineError::new(ErrorKind::InvalidAuction, "Nobody has said anything yet.")
}
