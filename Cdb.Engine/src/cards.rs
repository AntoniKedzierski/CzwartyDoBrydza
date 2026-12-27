//! Cards and hands. C#: `Enums/CardColor.cs`, `Enums/CardValue.cs`, `Card.cs`, `Hand.cs`.

use std::fmt;

use crate::error::{EngineError, ErrorKind};
use crate::numbered::numbered;

numbered!(CardColor {
    Clubs,
    Diamonds,
    Hearts,
    Spades
});
numbered!(CardValue {
    Two,
    Three,
    Four,
    Five,
    Six,
    Seven,
    Eight,
    Nine,
    Ten,
    Jack,
    Queen,
    King,
    Ace
});

pub const DECK: u64 = (1 << 52) - 1;
const SUIT: u64 = (1 << 13) - 1;

impl CardColor {
    pub fn is_major(self) -> bool {
        self >= CardColor::Hearts
    }

    pub fn mark(self) -> &'static str {
        ["♣", "♢", "♡", "♠"][self as usize]
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Card {
    pub value: CardValue,
    pub color: CardColor,
}

impl Card {
    /// `color * 13 + value`.
    pub fn index(self) -> usize {
        self.color as usize * 13 + self.value as usize
    }

    pub fn from_index(index: usize) -> Option<Card> {
        Some(Card {
            value: *CardValue::ALL.get(index % 13)?,
            color: *CardColor::ALL.get(index / 13)?,
        })
    }

    fn bit(self) -> u64 {
        1 << self.index()
    }
}

impl fmt::Display for Card {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        let value = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"][self.value as usize];
        write!(formatter, "{value}{}", self.color.mark())
    }
}

/// Thirteen cards, one bit for the index of each.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hand {
    bits: u64,
    points: i32,
    high_card_points: i32,
}

impl Hand {
    pub fn from_bits(bits: u64) -> Result<Hand, EngineError> {
        if bits == 0 {
            return Err(EngineError::new(ErrorKind::InvalidHand, "The hand is empty."));
        }
        if bits & !DECK != 0 || bits.count_ones() != 13 {
            return Err(EngineError::new(
                ErrorKind::InvalidHand,
                "A hand must hold thirteen different cards.",
            ));
        }
        Ok(Hand::of(bits))
    }

    pub(crate) fn from_cards(cards: impl IntoIterator<Item = u8>) -> Hand {
        Hand::of(cards.into_iter().fold(0, |bits, card| bits | 1 << card))
    }

    fn of(bits: u64) -> Hand {
        let mut points = 0;
        let mut high_card_points = 0;

        for &color in CardColor::ALL {
            let suit = suit_of(bits, color);
            let honours = (0..4).map(|rank| (rank + 1) * (suit >> (9 + rank) & 1) as i32).sum::<i32>();

            high_card_points += honours;
            points += honours + shape_points(suit);
        }

        Hand {
            bits,
            points,
            high_card_points,
        }
    }

    pub fn bits(self) -> u64 {
        self.bits
    }

    /// High card points with an adjustment for shape, which is what the ranges of a system count.
    pub fn points(self) -> i32 {
        self.points
    }

    pub fn high_card_points(self) -> i32 {
        self.high_card_points
    }

    pub fn holds(self, card: Card) -> bool {
        self.bits & card.bit() != 0
    }

    pub fn count(self, color: CardColor) -> i32 {
        suit_of(self.bits, color).count_ones() as i32
    }

    pub fn count_of(self, value: CardValue) -> i32 {
        CardColor::ALL.iter().filter(|&&color| self.holds(Card { value, color })).count() as i32
    }

    /// Twice the number of stops, so that a half is a whole number.
    pub fn half_stops(self, color: CardColor) -> i32 {
        let count = self.count(color);
        let has = |value| self.holds(Card { value, color });
        let mut halves = 0;

        if has(CardValue::Ace) {
            halves += 2;
        }
        if has(CardValue::King) {
            halves += if count == 1 { 1 } else { 2 };
        }
        if has(CardValue::Queen) && count >= 2 {
            halves += if count == 2 { 1 } else { 2 };
        }
        halves
    }

    pub fn longest_color(self) -> CardColor {
        let mut longest = CardColor::Spades;
        for &color in CardColor::ALL.iter().rev() {
            if self.count(color) > self.count(longest) {
                longest = color;
            }
        }
        longest
    }
}

fn suit_of(bits: u64, color: CardColor) -> u64 {
    bits >> (13 * color as usize) & SUIT
}

fn shape_points(suit: u64) -> i32 {
    let has = |value: CardValue| suit >> value as usize & 1 == 1;

    match suit.count_ones() {
        0 => 3,
        1 if has(CardValue::Jack) => 1,
        1 if has(CardValue::Queen) || has(CardValue::King) => 0,
        1 => 2,
        2 if has(CardValue::Jack) || has(CardValue::Queen) => 0,
        2 => 1,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::hand;

    #[test]
    fn points_with_and_without_shape() {
        let cases = [
            ("KQ5.A742.K83.J64", 13, 13),
            ("AK742.K83.K9.J64", 14, 15),
            ("AK742.K83.J9.K64", 14, 14),
            ("AK742.K83.Q9.K64", 15, 15),
            ("AK742.K83.QJ.K64", 16, 16),
            ("AK742.K832.A.K64", 17, 19),
            ("AK742.K832.K.K64", 16, 16),
            ("AK742.K832.Q.K64", 15, 15),
            ("AK742.K832.J.K64", 14, 15),
            ("AK742.K8432..K64", 13, 16),
        ];
        for (text, high_cards, with_shape) in cases {
            let hand = hand(text);
            assert_eq!((high_cards, with_shape), (hand.high_card_points(), hand.points()), "{text}");
        }
    }

    #[test]
    fn stops() {
        let cases = [
            ("A5432", 2),
            ("K5432", 2),
            ("K", 1),
            ("K5", 2),
            ("Q", 0),
            ("Q5", 1),
            ("Q54", 2),
            ("AKQ", 6),
            ("AKQ5", 6),
            ("KQ", 3),
            ("J5432", 0),
            ("", 0),
        ];
        for (spades, halves) in cases {
            let others = 13 - spades.len();
            let hearts = &"T9876"[..others.min(5)];
            let diamonds = &"T9876"[..(others - hearts.len()).min(5)];
            let clubs = &"T9876"[..others - hearts.len() - diamonds.len()];
            let hand = hand(&format!("{spades}.{hearts}.{diamonds}.{clubs}"));
            assert_eq!(halves, hand.half_stops(CardColor::Spades), "{spades}");
        }
    }

    #[test]
    fn longest_suit_prefers_the_higher_one_on_a_tie() {
        assert_eq!(CardColor::Hearts, hand("K5.A7432.K8.J643").longest_color());
        assert_eq!(CardColor::Hearts, hand("K5.A7432.K8432.J").longest_color());
    }

    #[test]
    fn a_hand_is_thirteen_cards_of_the_deck() {
        for bits in [0, 1, (1 << 14) - 1, 0xFFF | 1 << 60] {
            assert_eq!(ErrorKind::InvalidHand, Hand::from_bits(bits).unwrap_err().kind);
        }
    }

    #[test]
    fn cards_have_a_stable_index_and_a_label() {
        let mut labels = Vec::new();
        for index in 0..52 {
            let card = Card::from_index(index).unwrap();
            assert_eq!(index, card.index());
            labels.push(card.to_string());
        }
        assert_eq!(None, Card::from_index(52));
        assert_eq!(
            "2♣ 3♣ 4♣ 5♣ 6♣ 7♣ 8♣ 9♣ 10♣ J♣ Q♣ K♣ A♣ 2♢ 3♢ 4♢ 5♢ 6♢ 7♢ 8♢ 9♢ 10♢ J♢ Q♢ K♢ A♢ \
             2♡ 3♡ 4♡ 5♡ 6♡ 7♡ 8♡ 9♡ 10♡ J♡ Q♡ K♡ A♡ 2♠ 3♠ 4♠ 5♠ 6♠ 7♠ 8♠ 9♠ 10♠ J♠ Q♠ K♠ A♠",
            labels.join(" ")
        );
    }
}
