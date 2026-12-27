//! A single call. C#: `Enums/BidType.cs`, `Enums/BidColor.cs`, `Bidding/Bids/Bid.cs`, `Bidding/Bids/InterruptedBid.cs`.

use std::cmp::Ordering;
use std::fmt;

use crate::cards::CardColor;
use crate::numbered::numbered;

numbered!(BidType {
    Pass,
    Submit,
    Double,
    Redouble
});
numbered!(BidColor {
    NoColor,
    Clubs,
    Diamonds,
    Hearts,
    Spades,
    NoTrump
});

/// From clubs to no trump.
pub const DENOMINATIONS: [BidColor; 5] = [
    BidColor::Clubs,
    BidColor::Diamonds,
    BidColor::Hearts,
    BidColor::Spades,
    BidColor::NoTrump,
];

impl BidColor {
    pub fn suit(self) -> Option<CardColor> {
        match self {
            BidColor::NoColor | BidColor::NoTrump => None,
            _ => Some(CardColor::ALL[self as usize - 1]),
        }
    }

    pub fn is_major(self) -> bool {
        matches!(self, BidColor::Hearts | BidColor::Spades)
    }

    pub fn mark(self) -> &'static str {
        ["", "♣", "♢", "♡", "♠", "NT"][self as usize]
    }

    /// The level that makes game, for a real denomination.
    pub fn game_level(self) -> i32 {
        match self {
            BidColor::NoTrump => 3,
            BidColor::Hearts | BidColor::Spades => 4,
            _ => 5,
        }
    }
}

impl From<CardColor> for BidColor {
    fn from(color: CardColor) -> Self {
        BidColor::ALL[color as usize + 1]
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Bid {
    pub kind: BidType,
    pub color: BidColor,
    pub level: Option<i32>,
}

impl Bid {
    pub const PASS: Bid = Bid::without_level(BidType::Pass);
    pub const DOUBLE: Bid = Bid::without_level(BidType::Double);
    pub const REDOUBLE: Bid = Bid::without_level(BidType::Redouble);

    const fn without_level(kind: BidType) -> Bid {
        Bid {
            kind,
            color: BidColor::NoColor,
            level: None,
        }
    }

    pub fn submit(level: i32, color: BidColor) -> Bid {
        Bid {
            kind: BidType::Submit,
            color,
            level: Some(level),
        }
    }

    pub fn is_pass(self) -> bool {
        self.kind == BidType::Pass
    }

    pub fn is_submit(self) -> bool {
        self.kind == BidType::Submit
    }

    pub fn makes_game(self) -> bool {
        self.is_submit() && self.color != BidColor::NoColor && self.level.is_some_and(|level| level >= self.color.game_level())
    }

    /// `Bid.Equals` of C#, which is what the tree is searched with: a missing level on the other side matches any level.
    pub fn accepts(self, other: Bid) -> bool {
        self.kind == other.kind && self.color == other.color && (other.level.is_none() || other.level == self.level)
    }

    /// What variants of one bid are grouped by.
    pub fn code(self) -> (i32, BidType, BidColor) {
        (self.level.unwrap_or(0), self.kind, self.color)
    }

    /// The cheaper call first. A call without a level is cheaper than any with one.
    pub fn compare(&self, other: &Bid) -> Ordering {
        let rank = |color: BidColor| if color == BidColor::NoColor { 5 } else { color as u8 };
        self.level.cmp(&other.level).then(rank(self.color).cmp(&rank(other.color)))
    }
}

impl fmt::Display for Bid {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        match (self.kind, self.level) {
            (BidType::Pass, _) => formatter.write_str("Pass"),
            (BidType::Double, _) => formatter.write_str("X"),
            (BidType::Redouble, _) => formatter.write_str("XX"),
            (BidType::Submit, Some(level)) => write!(formatter, "{level}{}", self.color.mark()),
            (BidType::Submit, None) => formatter.write_str(self.color.mark()),
        }
    }
}

/// A call as it was made in an auction, with the call of an opponent it came after.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MadeCall {
    pub bid: Bid,
    pub interjection: Option<Bid>,
}
