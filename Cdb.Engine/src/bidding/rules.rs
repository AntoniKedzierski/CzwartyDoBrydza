//! Which calls a human may make now. C#: `Bidding/AuctionRules.cs`.

use super::auction::{Auction, Contract};
use super::call::{BidType, DENOMINATIONS};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LegalCalls {
    /// From clubs to no trump, 8 when nothing can be bid in the color any more.
    pub lowest_level: [i32; 5],
    pub can_double: bool,
    pub can_redouble: bool,
}

impl LegalCalls {
    pub fn of(auction: &Auction) -> LegalCalls {
        let of_opponents = |kind| {
            auction
                .last_meaningful()
                .is_some_and(|(index, bid)| bid.kind == kind && (auction.calls().len() - index) % 2 == 1)
        };

        LegalCalls {
            lowest_level: DENOMINATIONS.map(|color| auction.lowest_level(color)),
            can_double: of_opponents(BidType::Submit),
            can_redouble: of_opponents(BidType::Double),
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AuctionStatus {
    pub completed: bool,
    pub legal: LegalCalls,
    pub contract: Option<Contract>,
}

impl AuctionStatus {
    pub fn of(auction: &Auction) -> AuctionStatus {
        AuctionStatus {
            completed: auction.is_completed(),
            legal: LegalCalls::of(auction),
            contract: auction.contract(),
        }
    }
}
