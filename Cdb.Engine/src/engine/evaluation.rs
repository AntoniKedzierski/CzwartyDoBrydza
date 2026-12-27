//! What a pair knows about its combined hands. C#: `Bidding/AI/Eval/HandEvaluation.cs`.

use std::cmp::Reverse;

use crate::bidding::call::BidColor;
use crate::cards::{CardColor, CardValue, Hand};
use crate::system::json::BidNode;
use crate::system::range::NumberRange;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HandEvaluation {
    pub points: NumberRange,
    /// Lengths from clubs to spades.
    pub suits: [NumberRange; 4],
    pub aces: Option<i32>,
    pub kings: Option<i32>,
}

/// The suit with the most certain cards, and how many.
#[derive(Clone, Copy)]
pub struct BestSuit {
    pub color: CardColor,
    pub count: i32,
}

impl Default for HandEvaluation {
    fn default() -> Self {
        HandEvaluation {
            points: NumberRange::new(0, 40),
            suits: [NumberRange::new(0, 13); 4],
            aces: None,
            kings: None,
        }
    }
}

impl HandEvaluation {
    pub fn narrow(&mut self, node: &BidNode) {
        self.points.narrow(node.points_range);
        for &color in CardColor::ALL {
            self.suits[color as usize].narrow(node.suit_range(color));
        }
        self.aces = node.aces.or(self.aces);
        self.kings = node.kings.or(self.kings);
    }

    /// What this hand and the one held have together.
    pub fn combine(&self, hand: Hand) -> HandEvaluation {
        let mut points = NumberRange::exactly(hand.points());
        points.combine(self.points, 40);

        let suits = std::array::from_fn(|index| {
            let mut suit = NumberRange::exactly(hand.count(CardColor::ALL[index]));
            suit.combine(self.suits[index], 13);
            suit
        });

        let sum = |own: i32, other: Option<i32>| other.map(|other| own.saturating_add(other).min(4));
        HandEvaluation {
            points,
            suits,
            aces: sum(hand.count_of(CardValue::Ace), self.aces),
            kings: sum(hand.count_of(CardValue::King), self.kings),
        }
    }

    /// Any of the pairs of points and cards is surely there.
    fn has_any(&self, count: impl Fn(i32) -> bool, limits: [(i32, i32); 3]) -> bool {
        limits
            .iter()
            .any(|&(points, cards)| self.points.surely_at_least(points) && count(cards))
    }

    pub fn best_suit(&self) -> BestSuit {
        let rank = |color: CardColor| {
            let suit = self.suits[color as usize];
            (suit.lower.unwrap_or(0), suit.upper.unwrap_or(0))
        };
        // Spades first, and the first of equals stays.
        let best = CardColor::ALL.iter().rev().copied().min_by_key(|&color| Reverse(rank(color)));
        let color = best.unwrap_or(CardColor::Spades);
        BestSuit {
            color,
            count: rank(color).0,
        }
    }

    /// The longest certain suit, or no trump when it cannot be long enough.
    pub fn find_fit(&self) -> BidColor {
        let lower = |color: CardColor| self.suits[color as usize].lower.unwrap_or(0);
        let longest = CardColor::ALL.iter().rev().copied().min_by_key(|&color| Reverse(lower(color)));
        let color = longest.unwrap_or(CardColor::Spades);

        let limit = if color.is_major() { 7 } else { 8 };
        if self.suits[color as usize].surely_at_most(limit) {
            BidColor::NoTrump
        } else {
            color.into()
        }
    }

    pub fn fits_no_trump(&self) -> bool {
        self.suits.iter().all(|suit| suit.lower.is_none_or(|lower| lower >= 4))
    }

    pub fn good_to_play(&self, color: CardColor) -> bool {
        let suit = self.suits[color as usize];
        let limits = if color.is_major() {
            [(24, 8), (23, 9), (22, 10)]
        } else {
            [(27, 8), (25, 9), (24, 10)]
        };
        self.has_any(|cards| suit.surely_at_least(cards), limits)
    }

    /// The suit to play game in, when there is one.
    pub fn color_contract(&self) -> Option<BidColor> {
        let best = self.best_suit();
        let limits = if best.color.is_major() {
            [(24, 8), (24, 9), (23, 10)]
        } else {
            [(27, 8), (26, 9), (25, 10)]
        };
        (best.count >= 8 && (best.count >= 11 || self.has_any(|cards| best.count >= cards, limits))).then(|| best.color.into())
    }

    /// The suit to invite to game in, when there is one.
    pub fn color_invitation(&self) -> Option<BidColor> {
        let best = self.best_suit();
        let limits = if best.color.is_major() {
            [(24, 7), (23, 8), (22, 9)]
        } else {
            [(26, 7), (25, 8), (24, 9)]
        };
        (best.count >= 7 && (best.count >= 10 || self.has_any(|cards| best.count >= cards, limits))).then(|| best.color.into())
    }

    /// The suit to support at the two level, when there is one.
    pub fn weak_support(&self) -> Option<BidColor> {
        let best = self.best_suit();
        let strong_enough = self.points.lower.is_none_or(|lower| (21..26).contains(&lower));
        (best.count >= 7 && strong_enough).then(|| best.color.into())
    }

    pub fn can_claim_no_trump(&self) -> bool {
        !self.points.surely_at_most(25) && (self.suits.iter().all(|suit| suit.surely_at_least(4)) || self.points.surely_at_least(28))
    }

    pub fn should_invite_to_no_trump(&self) -> bool {
        !self.points.surely_at_most(23) && self.suits.iter().all(|suit| suit.surely_at_least(3))
    }
}
