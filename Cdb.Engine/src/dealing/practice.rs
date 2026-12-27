//! A deal in which one seat holds a hand for a given bid. C#: `Dealing/PracticeDealer.cs`.

use super::generator::shuffled;
use super::random::DealRandom;
use crate::cards::{CardColor, Hand};
use crate::seats::Seat;
use crate::system::json::BidNode;

/// Only ranges nothing can satisfy ever get this far.
const MAX_ATTEMPTS: usize = 3000;

/// Lengths from spades to clubs, and how many holdings have that shape.
type Shape = ([usize; 4], f64);

/// None when no hand can satisfy the bid. Without a bid the deal is simply random.
pub fn deal(random: &mut DealRandom, target: Option<&BidNode>, seat: Seat) -> Option<[Hand; 4]> {
    let Some(target) = target else {
        return Some(shuffled(random));
    };

    // The hand is built rather than waited for: a shape the bid allows is drawn first, and only the cards are drawn again.
    let shapes = shapes_for(target);
    let total: f64 = shapes.iter().map(|(_, weight)| weight).sum();
    if shapes.is_empty() {
        return None;
    }

    for _ in 0..MAX_ATTEMPTS {
        let suits: [[u8; 13]; 4] = std::array::from_fn(|color| {
            let mut suit = std::array::from_fn(|value| (color * 13 + value) as u8);
            random.shuffle(&mut suit);
            suit
        });
        let lengths = pick(&shapes, total, random);
        let from_spades = || suits.iter().rev().zip(lengths);

        let hand = Hand::from_cards(from_spades().flat_map(|(suit, length)| suit[..length].iter().copied()));
        if !target.matches(hand) {
            continue;
        }

        let mut rest: Vec<u8> = from_spades().flat_map(|(suit, length)| suit[length..].iter().copied()).collect();
        random.shuffle(&mut rest);

        let mut others = rest.chunks(13);
        return Some(std::array::from_fn(|index| {
            if index == seat as usize {
                hand
            } else {
                Hand::from_cards(others.next().unwrap_or_default().iter().copied())
            }
        }));
    }
    None
}

fn shapes_for(target: &BidNode) -> Vec<Shape> {
    let limits = |color| {
        let range = target.suit_range(color).unwrap_or_default();
        range.lower.unwrap_or(0).clamp(0, 13) as usize..=range.upper.unwrap_or(13).clamp(0, 13) as usize
    };
    let clubs = limits(CardColor::Clubs);
    let mut shapes = Vec::new();

    for spades in limits(CardColor::Spades) {
        for hearts in limits(CardColor::Hearts) {
            for diamonds in limits(CardColor::Diamonds) {
                let Some(left) = 13usize.checked_sub(spades + hearts + diamonds).filter(|left| clubs.contains(left)) else {
                    continue;
                };
                let weight = holdings(spades) * holdings(hearts) * holdings(diamonds) * holdings(left);
                shapes.push(([spades, hearts, diamonds, left], weight));
            }
        }
    }
    shapes
}

fn pick(shapes: &[Shape], total: f64, random: &mut DealRandom) -> [usize; 4] {
    let mut target = random.next_double() * total;
    let picked = shapes.iter().find(|(_, weight)| {
        target -= weight;
        target <= 0.0
    });
    picked.or(shapes.last()).map(|(lengths, _)| *lengths).unwrap_or_default()
}

/// Holdings of this length in one suit.
fn holdings(length: usize) -> f64 {
    (0..length).fold(1.0, |result, i| result * (13 - i) as f64 / (i + 1) as f64)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dealing::generator::Deal;
    use crate::testing::node;

    #[test]
    fn gives_the_seat_a_hand_for_the_bid() {
        let target = node("1S").pts("12-14").s("5+").h("-3");
        for index in 0..50 {
            let hands = deal(&mut DealRandom::for_deal(Some("practice"), index), Some(&target), Seat::South).unwrap();
            assert!(target.matches(hands[Seat::South as usize]));
            assert!(Deal::new(Seat::North, hands).is_ok());
        }
    }

    #[test]
    fn gives_up_on_a_bid_nobody_can_hold() {
        let target = node("1S").s("7+").h("7+");
        assert_eq!(None, deal(&mut DealRandom::from_seed(Some("x")), Some(&target), Seat::North));
    }
}
