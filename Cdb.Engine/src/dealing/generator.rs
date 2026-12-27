//! Deals without conditions. C#: `Dealing/DealGenerator.cs`.

use super::random::DealRandom;
use crate::bidding::auction::Contract;
use crate::cards::{DECK, Hand};
use crate::error::{EngineError, ErrorKind};
use crate::seats::Seat;

/// The hands are north, east, south, west.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Deal {
    pub dealer: Seat,
    pub hands: [Hand; 4],
}

impl Deal {
    pub fn new(dealer: Seat, hands: [Hand; 4]) -> Result<Deal, EngineError> {
        // Thirteen cards each, so together they are the deck only when no card comes twice.
        if hands.iter().fold(0, |deck, hand| deck | hand.bits()) != DECK {
            return Err(EngineError::new(ErrorKind::InvalidDeal, "The four hands do not make a whole deck."));
        }
        Ok(Deal { dealer, hands })
    }

    pub fn hand(&self, seat: Seat) -> Hand {
        self.hands[seat as usize]
    }

    /// Points of the declaring side and its trumps. Without a trump suit only the high cards count.
    pub fn pair_strength(&self, contract: &Contract) -> (i32, Option<i32>) {
        let hands = contract.declarer.pair().seats().map(|seat| self.hand(seat));
        let sum = |value: &dyn Fn(Hand) -> i32| hands.into_iter().map(value).sum();
        match contract.color.suit() {
            Some(suit) => (sum(&|hand| hand.points()), Some(sum(&|hand| hand.count(suit)))),
            None => (sum(&|hand| hand.high_card_points()), None),
        }
    }

    /// The same cards with everybody moved this many places round the table.
    pub fn turned(&self, places: usize) -> Deal {
        Deal {
            dealer: self.dealer.plus(places),
            hands: std::array::from_fn(|seat| self.hands[(seat + 4 - places % 4) % 4]),
        }
    }
}

/// The dealer goes round the table from north.
pub fn generate(count: usize, seed: Option<&str>) -> Vec<Deal> {
    let mut random = DealRandom::from_seed(seed);
    (0..count)
        .map(|index| Deal {
            dealer: Seat::North.plus(index % 4),
            hands: shuffled(&mut random),
        })
        .collect()
}

pub(super) fn shuffled(random: &mut DealRandom) -> [Hand; 4] {
    let mut deck: [u8; 52] = std::array::from_fn(|index| index as u8);
    random.shuffle(&mut deck);
    std::array::from_fn(|seat| Hand::from_cards(deck[seat * 13..(seat + 1) * 13].iter().copied()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::bidding::call::DENOMINATIONS;
    use crate::cards::CardColor;
    use crate::scoring::Doubling;
    use crate::testing::{snapshot, write_hand};

    #[test]
    fn boards_match_the_clients() {
        let cases = [
            ("test", 0, "KJT94.T85.K93.72 Q76.A32.Q875.Q83 832.QJ97.T4.JT54 A5.K64.AJ62.AK96"),
            ("test", 1, "QJ53.K854.T87.63 K9.JT9.A96.J8752 T64.Q632.J42.K94 A872.A7.KQ53.AQT"),
            ("Łódź-42", 0, "KT964.J5.64.AK63 32.AQ94.J85.9742 8.KT8632.A73.JT5 AQJ75.7.KQT92.Q8"),
            ("Łódź-42", 1, "Q87.QJT74.KJ65.4 AJ964.K832.Q93.T T3.9.A742.Q98752 K52.A65.T8.AKJ63"),
        ];
        for (seed, index, expected) in cases {
            let deal = generate(index + 1, Some(seed))[index];
            assert_eq!(index, deal.dealer as usize);
            assert_eq!(expected, deal.hands.map(write_hand).join(" "));
        }
    }

    #[test]
    fn a_deal_is_the_whole_deck() {
        let hands = generate(1, Some("test"))[0].hands;
        assert!(Deal::new(Seat::North, hands).is_ok());

        let error = Deal::new(Seat::North, [hands[0], hands[1], hands[2], hands[0]]).unwrap_err();
        assert_eq!(ErrorKind::InvalidDeal, error.kind);
    }

    #[test]
    fn hands_and_pairs_are_described_as_recorded() {
        let deals = generate(50, Some("strength"));
        let lines = deals.iter().map(|deal| {
            let hand = deal.hand(Seat::North);
            let lengths = [3, 2, 1, 0].map(|color| hand.count(CardColor::ALL[color]).to_string()).join(" ");
            let pairs = DENOMINATIONS.map(|color| {
                let contract = Contract {
                    declarer: Seat::West,
                    level: 2,
                    color,
                    doubling: Doubling::None,
                };
                let (points, trumps) = deal.pair_strength(&contract);
                format!("{points}/{}", trumps.map_or(String::new(), |trumps| trumps.to_string()))
            });
            format!("{} {} {lengths}|{}", hand.points(), hand.high_card_points(), pairs.join(" "))
        });
        assert_eq!(snapshot("Strength").lines().collect::<Vec<_>>(), lines.collect::<Vec<_>>());
    }
}
