//! A deal bid out by four engines. C#: `Bidding/BotAuction.cs`.

use super::{Choice, SeatEngine};
use crate::bidding::auction::{Auction, Contract};
use crate::dealing::generator::Deal;
use crate::seats::Seat;
use crate::system::System;

/// An auction this long has gone wrong.
pub const MAX_CALLS: usize = 60;
pub const TOO_LONG: &str = "The auction did not finish within the allowed number of bids.";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BotAuction {
    pub choices: Vec<Choice>,
    /// None when the board was passed out or the auction failed.
    pub contract: Option<Contract>,
    pub error: Option<String>,
}

pub fn run(system: &System, deal: &Deal) -> BotAuction {
    let mut auction = Auction::new(deal.dealer);
    let mut engines: [SeatEngine; 4] = std::array::from_fn(|seat| SeatEngine::new(system, deal.hands[seat], Seat::ALL[seat]));
    let mut choices = Vec::new();

    let error = loop {
        if auction.is_completed() {
            break None;
        }
        if choices.len() >= MAX_CALLS {
            break Some(TOO_LONG.to_string());
        }

        match engines[auction.turn() as usize].choose(&auction) {
            Ok(choice) => {
                if let Err(reason) = auction.submit(choice.bid) {
                    break Some(reason.to_string());
                }
                choices.push(choice);
            }
            Err(error) => break Some(error),
        }
    };

    BotAuction {
        choices,
        contract: if error.is_none() { auction.contract() } else { None },
        error,
    }
}
