//! The opening lead of a bot, by the rules a partner can read: his suit, the top of a sequence, the fourth best from an honour. There is no
//! such thing in the C# engine.

use crate::bidding::auction::Auction;
use crate::bidding::explain::explain;
use crate::cards::{Card, CardColor, CardValue, Hand};
use crate::error::{EngineError, ErrorKind};
use crate::seats::Seat;
use crate::system::System;

/// Bidding a suit shows this many cards in it. Artificial bids promise less or nothing.
const SHOWN_LENGTH: i32 = 4;

/// What the leader knows about one of his suits.
struct Suit {
    color: CardColor,
    /// From the highest.
    cards: Vec<CardValue>,
    shown_by_partner: bool,
    shown_by_declarers: bool,
}

/// What the left opponent of the declarer leads, once the auction is over.
pub fn opening_lead(system: &System, hand: Hand, auction: &Auction) -> Result<Card, EngineError> {
    let refused = |message| EngineError::new(ErrorKind::InvalidAuction, message);
    if !auction.is_completed() {
        return Err(refused("The auction is not over yet."));
    }
    let contract = auction
        .contract()
        .ok_or_else(|| refused("Nobody leads when everybody has passed."))?;

    let partner = contract.declarer.left_opponent().partner();
    let by_partner = shown_suits(system, auction, |seat| seat == partner);
    let by_declarers = shown_suits(system, auction, |seat| seat.pair() == contract.declarer.pair());

    let mut best: Option<(i32, Card)> = None;
    for &color in CardColor::ALL.iter().rev() {
        let suit = Suit {
            color,
            cards: cards_of(hand, color),
            shown_by_partner: by_partner.contains(&color),
            shown_by_declarers: by_declarers.contains(&color),
        };
        if suit.cards.is_empty() {
            continue;
        }

        let (appeal, value) = match contract.color.suit() {
            None => (suit.appeal_at_no_trump(), suit.card_at_no_trump()),
            Some(trumps) if trumps == color => (suit.appeal_as_trumps(), suit.card_of_trumps()),
            Some(trumps) => (suit.appeal_beside_trumps(hand.count(trumps)), suit.card_beside_trumps()),
        };
        // The first of equals, which is the higher suit.
        if best.is_none_or(|(most, _)| appeal > most) {
            best = Some((appeal, Card { value, color }));
        }
    }
    best.map(|(_, card)| card).ok_or_else(|| refused("The leader has no cards."))
}

/// The suits these seats have really shown. A bid the system does not know is taken for a natural one.
fn shown_suits(system: &System, auction: &Auction, of: impl Fn(Seat) -> bool) -> Vec<CardColor> {
    let mut shown = Vec::new();
    let mut so_far = Auction::new(auction.dealer);

    for (index, &call) in auction.calls().iter().enumerate() {
        if so_far.submit(call).is_err() {
            break;
        }
        if !of(auction.bidder(index)) || !call.is_submit() {
            continue;
        }

        let nodes = explain(system, &so_far).map(|(_, nodes)| nodes).unwrap_or_default();
        if nodes.is_empty() {
            shown.extend(call.color.suit());
            continue;
        }
        shown.extend(CardColor::ALL.iter().copied().filter(|&color| {
            nodes.iter().all(|&node| {
                let range = system.node(node).written.suit_range(color);
                range.is_some_and(|range| range.surely_at_least(SHOWN_LENGTH))
            })
        }));
    }
    shown
}

fn cards_of(hand: Hand, color: CardColor) -> Vec<CardValue> {
    let held = |&value: &CardValue| hand.holds(Card { value, color });
    CardValue::ALL.iter().rev().copied().filter(held).collect()
}

impl Suit {
    fn length(&self) -> i32 {
        self.cards.len() as i32
    }

    fn holds(&self, value: CardValue) -> bool {
        self.cards.contains(&value)
    }

    fn has_honour(&self) -> bool {
        self.cards[0] >= CardValue::Ten
    }

    fn is_major(&self) -> bool {
        self.color.is_major()
    }

    /// Whether the two highest cards are neighbours, the lower of them a ten at least.
    fn has_pair(&self) -> bool {
        self.cards.len() >= 2 && self.cards[1] >= CardValue::Ten && self.gap(0) == 1
    }

    /// Three in a row, or two and the next but one: KQJ, QJ9.
    fn has_sequence(&self) -> bool {
        self.has_pair() && self.cards.len() >= 3 && self.gap(1) <= 2
    }

    fn gap(&self, index: usize) -> usize {
        self.cards[index] as usize - self.cards[index + 1] as usize
    }

    /// The fourth best from an honour, the lowest of three. Without an honour the second best, and the higher of two.
    fn spot_card(&self) -> CardValue {
        match self.cards.len() {
            1 | 2 => self.cards[0],
            3 if self.has_honour() => self.cards[2],
            _ if self.has_honour() => self.cards[3],
            _ => self.cards[1],
        }
    }

    fn appeal_at_no_trump(&self) -> i32 {
        let sequence = self.has_sequence() && self.length() >= 4;
        if sequence && self.length() >= 5 {
            return 120 + self.length();
        }
        if self.shown_by_partner {
            return 110;
        }

        let shape = 10 * self.length() + i32::from(self.is_major());
        let strength = if sequence { 25 } else { 5 * i32::from(self.has_honour()) };
        shape + strength - if self.shown_by_declarers { 35 } else { 0 }
    }

    fn card_at_no_trump(&self) -> CardValue {
        // From a long suit two honours are not enough to give one of them away.
        if self.has_sequence() || self.cards.len() == 3 && self.has_pair() {
            self.cards[0]
        } else {
            self.spot_card()
        }
    }

    fn appeal_beside_trumps(&self, trumps: i32) -> i32 {
        let can_ruff = (1..=3).contains(&trumps);
        let has_ace = self.holds(CardValue::Ace);

        let appeal = if has_ace && self.holds(CardValue::King) {
            100
        } else if self.cards.len() == 1 && can_ruff && self.cards[0] != CardValue::King {
            90
        } else if self.shown_by_partner {
            85
        } else if self.has_sequence() && !has_ace {
            75 + self.cards[0] as i32 - CardValue::Ten as i32
        } else if self.has_pair() && !has_ace {
            60 + self.cards[0] as i32 - CardValue::Ten as i32
        } else if has_ace {
            10
        } else if !self.has_honour() || self.cards[0] == CardValue::Ten {
            if self.cards.len() == 2 && can_ruff {
                52
            } else {
                46 + self.length().min(4)
            }
        } else if self.cards.len() <= 2 {
            20
        } else {
            // Away from a lone king, queen or jack: worth it only when nothing safer is left.
            34 + self.length().min(5)
        };
        appeal - if self.shown_by_declarers { 40 } else { 0 }
    }

    fn card_beside_trumps(&self) -> CardValue {
        // Never away from an ace, which may not take a trick later.
        if self.holds(CardValue::Ace) || self.has_pair() {
            self.cards[0]
        } else {
            self.spot_card()
        }
    }

    fn appeal_as_trumps(&self) -> i32 {
        if self.cards[0] >= CardValue::Jack || self.cards.len() == 1 {
            15
        } else {
            40
        }
    }

    fn card_of_trumps(&self) -> CardValue {
        if self.has_sequence() {
            self.cards[0]
        } else {
            self.cards[self.cards.len() - 1]
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{TestNode, auction, build, hand, node, seed};

    fn lead_with<const O: usize, const D: usize>(openings: [TestNode; O], defences: [TestNode; D], held: &str, calls: &str) -> String {
        opening_lead(&build(openings, defences), hand(held), &auction(calls))
            .unwrap()
            .to_string()
    }

    fn lead(held: &str, calls: &str) -> String {
        lead_with([], [], held, calls)
    }

    #[test]
    fn against_no_trump() {
        let cases = [
            ("K9742.853.Q6.J84", "4♠"),
            ("QJ974.A53.86.K84", "Q♠"),
            ("87542.K53.Q6.J84", "7♠"),
            ("KQJ7.98.8642.973", "K♠"),
            ("AK742.853.96.J84", "4♠"),
            ("83.72.KJ8642.973", "6♢"),
        ];
        for (held, expected) in cases {
            assert_eq!(expected, lead(held, "1NT p 3NT p p p"), "{held}");
        }
    }

    #[test]
    fn against_a_suit() {
        let cases = [
            ("742.AK53.Q964.J8", "A♡"),
            ("742.8.Q9643.J852", "8♡"),
            ("742.QJT3.K964.J8", "Q♡"),
            ("742.A853.A964.92", "9♣"),
            ("7.A853.KQ64.9732", "K♢"),
            ("7432.A8.A964.A92", "2♠"),
        ];
        for (held, expected) in cases {
            assert_eq!(expected, lead(held, "1S p 4S p p p"), "{held}");
        }
    }

    #[test]
    fn listens_to_the_auction() {
        let cases = [
            // The suit of partner, with the ace when there are trumps.
            ("K9742.853.93.J84", "1NT p 2NT 3D 3NT p p p", "9♢"),
            ("742.A853.K964.J8", "1S p 2S 3H 4S p p p", "A♡"),
            // Not the suit of the opponents.
            ("K9742.K853.Q6.J8", "1S p 1NT p 3NT p p p", "3♡"),
        ];
        for (held, calls, expected) in cases {
            assert_eq!(expected, lead(held, calls), "{held}");
        }
    }

    #[test]
    fn an_artificial_bid_shows_nothing() {
        let (held, calls) = ("Q9742.853.K6.J84", "1C 1NT p p p");
        assert_eq!("4♣", lead_with([node("1C").c("4+")], [], held, calls));
        assert_eq!("4♠", lead_with([node("1C").pts("12+")], [], held, calls));
    }

    #[test]
    fn only_after_a_contract() {
        let system = build([], []);
        for calls in ["1NT p", "p p p p"] {
            let error = opening_lead(&system, hand("K9742.853.Q6.J84"), &auction(calls)).unwrap_err();
            assert_eq!(ErrorKind::InvalidAuction, error.kind, "{calls}");
        }
    }

    #[test]
    fn the_card_is_always_one_of_the_hand() {
        let system = seed("WJ Jassem");
        for deal in crate::dealing::generator::generate(300, Some("lead")) {
            let result = crate::engine::bot_auction::run(&system, &deal);
            let Some(contract) = result.contract else {
                continue;
            };
            let mut auction = Auction::new(deal.dealer);
            for choice in &result.choices {
                auction.submit(choice.bid).unwrap();
            }
            let held = deal.hands[contract.declarer.left_opponent() as usize];
            assert!(held.holds(opening_lead(&system, held, &auction).unwrap()));
        }
    }
}
