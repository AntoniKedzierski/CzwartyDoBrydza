//! Short text for hands (`AKQ32.K54.762.J8`, spades first), calls (`1H 2NT p X XX`) and ranges, and small systems written inside a
//! test. The same notation as `Cdb.Engine.Tests`.

use std::io::Read;
use std::ops::Deref;

use flate2::read::GzDecoder;
use uuid::Uuid;

use crate::bidding::auction::Auction;
use crate::bidding::call::{Bid, BidColor, BidType};
use crate::cards::Hand;
use crate::seats::Seat;
use crate::system::System;
use crate::system::json::{BidNode, DEFENCES, OPENINGS, Root, SystemDocument, dump};
use crate::system::range::NumberRange;

pub const SEEDS: [&str; 2] = ["Naturalny", "WJ Jassem"];

const RANKS: &str = "23456789TJQKA";
const STRAINS: [&str; 6] = ["", "C", "D", "H", "S", "NT"];

pub fn hand(text: &str) -> Hand {
    let mut bits = 0;
    for (index, suit) in text.split('.').enumerate() {
        for rank in suit.chars() {
            bits |= 1 << ((3 - index) * 13 + RANKS.find(rank).unwrap());
        }
    }
    Hand::from_bits(bits).unwrap()
}

pub fn write_hand(hand: Hand) -> String {
    let suit = |color: usize| (0..13).rev().filter(move |value| hand.bits() >> (color * 13 + value) & 1 == 1);
    let suits: [String; 4] = std::array::from_fn(|index| suit(3 - index).map(|value| &RANKS[value..=value]).collect());
    suits.join(".")
}

pub fn call(text: &str) -> Bid {
    match text {
        "p" => Bid::PASS,
        "X" => Bid::DOUBLE,
        "XX" => Bid::REDOUBLE,
        _ => {
            let color = STRAINS.iter().position(|strain| *strain == &text[1..]).unwrap();
            Bid::submit(text[..1].parse().unwrap(), BidColor::ALL[color])
        }
    }
}

pub fn write(bid: Bid) -> String {
    match bid.kind {
        BidType::Pass => "p".to_string(),
        BidType::Double => "X".to_string(),
        BidType::Redouble => "XX".to_string(),
        BidType::Submit => format!("{}{}", bid.level.unwrap(), STRAINS[bid.color as usize]),
    }
}

pub fn calls(text: &str) -> Vec<Bid> {
    text.split_whitespace().map(call).collect()
}

/// North deals.
pub fn auction(text: &str) -> Auction {
    Auction::replay(Seat::North, &calls(text)).unwrap()
}

/// `12-14`, `5+`, `-9` (at most nine) or `4`.
pub fn range(text: &str) -> NumberRange {
    let number = |text: &str| text.parse::<i32>().unwrap();
    if let Some(lower) = text.strip_suffix('+') {
        NumberRange::new(number(lower), None)
    } else if let Some(upper) = text.strip_prefix('-') {
        NumberRange::new(None, number(upper))
    } else if let Some((lower, upper)) = text.split_once('-') {
        NumberRange::new(number(lower), number(upper))
    } else {
        NumberRange::exactly(number(text))
    }
}

#[derive(Clone)]
pub struct TestNode(BidNode);

pub fn node(text: &str) -> TestNode {
    let bid = call(text);
    TestNode(BidNode {
        node_id: Uuid::new_v4(),
        kind: bid.kind,
        color: bid.color,
        value: bid.level,
        condition: Some(format!("{text} ")),
        ..Default::default()
    })
}

impl TestNode {
    pub fn with(mut self, change: impl FnOnce(&mut BidNode)) -> Self {
        change(&mut self.0);
        self
    }

    pub fn pts(self, text: &str) -> Self {
        self.with(|node| {
            node.points_range = Some(range(text));
            node.condition = node.condition.take().map(|condition| condition + text);
        })
    }

    pub fn s(self, text: &str) -> Self {
        self.with(|node| node.spades_card_range = Some(range(text)))
    }

    pub fn h(self, text: &str) -> Self {
        self.with(|node| node.hearts_card_range = Some(range(text)))
    }

    pub fn d(self, text: &str) -> Self {
        self.with(|node| node.diamonds_card_range = Some(range(text)))
    }

    pub fn c(self, text: &str) -> Self {
        self.with(|node| node.clubs_card_range = Some(range(text)))
    }

    pub fn after(self, text: &str) -> Self {
        self.with(|node| node.interjections = calls(text).into_iter().map(Into::into).collect())
    }

    pub fn next(self, nodes: impl IntoIterator<Item = TestNode>) -> Self {
        self.with(|node| node.next_bids = nodes.into_iter().map(|child| child.0).collect())
    }
}

impl Deref for TestNode {
    type Target = BidNode;

    fn deref(&self) -> &BidNode {
        &self.0
    }
}

pub fn document(roots: Vec<(&str, Vec<TestNode>)>) -> SystemDocument {
    fn alternate(nodes: &mut [BidNode], opener: bool) {
        for node in nodes {
            node.opener_bid = opener;
            alternate(&mut node.next_bids, !opener);
        }
    }

    let mut document = SystemDocument {
        system_name: "Test".to_string(),
        ..Default::default()
    };
    for (name, nodes) in roots {
        let mut bids: Vec<_> = nodes.into_iter().map(|node| node.0).collect();
        alternate(&mut bids, true);
        document.roots.push(Root {
            name: Some(name.to_string()),
            bids,
        });
    }
    document
}

pub fn build<const O: usize, const D: usize>(openings: [TestNode; O], defences: [TestNode; D]) -> System {
    build_roots(vec![(OPENINGS, openings.to_vec()), (DEFENCES, defences.to_vec())])
}

pub fn build_roots(roots: Vec<(&str, Vec<TestNode>)>) -> System {
    System::load(&dump(&document(roots), false)).unwrap()
}

pub fn tests_file(path: &str) -> Vec<u8> {
    let folder = concat!(env!("CARGO_MANIFEST_DIR"), "/../Cdb.Engine.Tests");
    std::fs::read(format!("{folder}/{path}")).unwrap()
}

pub fn snapshot(name: &str) -> String {
    String::from_utf8(tests_file(&format!("Snapshots/{name}.txt")))
        .unwrap()
        .replace("\r\n", "\n")
}

pub fn seed_json(name: &str) -> String {
    let mut text = String::new();
    GzDecoder::new(&tests_file(&format!("Systems/{name}.json.gz"))[..])
        .read_to_string(&mut text)
        .unwrap();
    text.replace("\r\n", "\n")
}

pub fn seed(name: &str) -> System {
    System::load(&seed_json(name)).unwrap()
}
