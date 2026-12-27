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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::bidding::call::Bid;
    use crate::testing::{auction, write};

    #[test]
    fn describes_where_the_auction_stands() {
        let cases = [
            ("", false, None),
            ("p p p p", true, None),
            ("1H X", false, Some("North 1H Doubled")),
            ("1C p 1H p 4H p p p", true, Some("South 4H None")),
        ];
        for (text, completed, expected) in cases {
            let status = AuctionStatus::of(&auction(text));
            let contract = status.contract.map(|contract| {
                let bid = write(Bid::submit(contract.level, contract.color));
                format!("{} {bid} {}", contract.declarer.name(), contract.doubling.name())
            });
            assert_eq!((completed, expected), (status.completed, contract.as_deref()), "{text}");
        }
    }

    #[test]
    fn a_person_may_make_only_these_calls() {
        let cases = [
            ("", [1, 1, 1, 1, 1], false, false),
            ("1H", [2, 2, 2, 1, 1], true, false),
            ("1H X", [2, 2, 2, 1, 1], false, true),
            ("1H X p", [2, 2, 2, 1, 1], false, false),
            ("1H p p", [2, 2, 2, 1, 1], true, false),
            ("7S", [8, 8, 8, 8, 7], true, false),
        ];
        for (text, lowest_level, can_double, can_redouble) in cases {
            let expected = LegalCalls {
                lowest_level,
                can_double,
                can_redouble,
            };
            assert_eq!(expected, LegalCalls::of(&auction(text)), "{text}");
        }
    }
}
