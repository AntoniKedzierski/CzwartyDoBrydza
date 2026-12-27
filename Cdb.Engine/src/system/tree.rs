//! Nodes, roots and lookups, linked once at load time. C#: `Bidding/Bids/BidNode.cs`, `Bidding/Bids/Root.cs`, `Bidding/AI/BiddingSystem.cs`.

use std::collections::HashMap;

use uuid::Uuid;

use super::json::{self, BidNode, DEFENCES, OPENINGS, SystemDocument};
use crate::bidding::call::{Bid, BidColor, MadeCall};
use crate::cards::Hand;
use crate::engine::evaluation::HandEvaluation;
use crate::error::EngineError;

/// Where a node is in [`System`]. It is the identity of the node: ids in a document may repeat.
pub type NodeIndex = usize;

pub struct Node {
    /// The node as it was written, without its children.
    pub written: BidNode,
    pub bid: Bid,
    pub interjections: Vec<Bid>,
    pub parent: Option<NodeIndex>,
    /// What may be bid after this: its children and those of its continuation, without the disabled ones.
    pub next: Vec<NodeIndex>,
}

impl Node {
    pub fn accepts(&self, interjection: Option<Bid>) -> bool {
        interjection.is_some_and(|actual| self.interjections.iter().any(|named| named.accepts(actual)))
    }
}

/// A system that never changes, so any number of engines on any threads may share it.
pub struct System {
    name: String,
    document: String,
    nodes: Vec<Node>,
    openings: Vec<NodeIndex>,
    defences: Vec<NodeIndex>,
}

/// A step of a sequence looked up in the tree: a call from an auction, or a node of a path.
#[derive(Clone, Copy)]
pub enum Step {
    Call(MadeCall),
    Node(NodeIndex),
}

impl System {
    pub fn load(json: &str) -> Result<System, EngineError> {
        Ok(System::link(json::parse(json)?))
    }

    fn link(document: SystemDocument) -> System {
        let mut system = System {
            name: document.system_name.clone(),
            document: json::dump(&document, false),
            nodes: Vec::new(),
            openings: Vec::new(),
            defences: Vec::new(),
        };

        let mut roots = HashMap::new();
        let mut children = Vec::new();
        for root in document.roots {
            let tops: Vec<_> = root.bids.into_iter().map(|bid| system.add(bid, None, &mut children)).collect();
            roots.entry(root.name.unwrap_or_default()).or_insert(tops);
        }
        system.openings = roots.remove(OPENINGS).unwrap_or_default();
        system.defences = roots.remove(DEFENCES).unwrap_or_default();

        let mut by_id = HashMap::new();
        for (index, node) in system.nodes.iter().enumerate() {
            by_id.entry(node.written.node_id).or_insert(index);
        }

        for index in 0..system.nodes.len() {
            let target = system.nodes[index].written.continuation_node_id.and_then(|id| by_id.get(&id));
            let continued = target.map_or(&[][..], |&target| &children[target]);
            let next = children[index].iter().chain(continued).copied();
            system.nodes[index].next = next.filter(|&child| !system.nodes[child].written.is_disabled).collect();
        }
        system
    }

    /// Depth first, a parent before its children.
    fn add(&mut self, mut written: BidNode, parent: Option<NodeIndex>, children: &mut Vec<Vec<NodeIndex>>) -> NodeIndex {
        let index = self.nodes.len();
        let next_bids = std::mem::take(&mut written.next_bids);

        self.nodes.push(Node {
            bid: written.bid(),
            interjections: written.interjections.iter().map(json::PlainBid::bid).collect(),
            parent,
            next: Vec::new(),
            written,
        });
        children.push(Vec::new());
        children[index] = next_bids.into_iter().map(|child| self.add(child, Some(index), children)).collect();
        index
    }

    pub fn name(&self) -> &str {
        &self.name
    }

    pub fn dump(&self, indented: bool) -> String {
        if !indented {
            return self.document.clone();
        }
        // Read back rather than kept twice, since hardly anybody asks for it.
        json::parse(&self.document).map_or_else(|_| self.document.clone(), |document| json::dump(&document, true))
    }

    pub fn node(&self, index: NodeIndex) -> &Node {
        &self.nodes[index]
    }

    pub fn nodes(&self) -> &[Node] {
        &self.nodes
    }

    pub fn openings(&self) -> &[NodeIndex] {
        &self.openings
    }

    pub fn defences(&self) -> &[NodeIndex] {
        &self.defences
    }

    pub fn find_opening(&self, id: Uuid) -> Option<NodeIndex> {
        self.openings.iter().copied().find(|&index| self.nodes[index].written.node_id == id)
    }

    /// Only a defence that can be practised: switched on, answering named bids and being a bid of its own.
    pub fn find_defence(&self, id: Uuid) -> Option<NodeIndex> {
        self.defences.iter().copied().find(|&index| {
            let node = &self.nodes[index];
            node.written.node_id == id && !node.written.is_disabled && !node.written.go_to_openings && !node.interjections.is_empty()
        })
    }

    pub fn ancestors(&self, index: NodeIndex) -> impl Iterator<Item = NodeIndex> {
        std::iter::successors(Some(index), |&node| self.nodes[node].parent)
    }

    /// From the top of the tree down to the node.
    pub fn path(&self, index: NodeIndex) -> Vec<NodeIndex> {
        let mut path: Vec<_> = self.ancestors(index).collect();
        path.reverse();
        path
    }

    /// Whether the hand could make the earlier bids of the same player too.
    pub fn matches_path(&self, index: NodeIndex, hand: Hand) -> bool {
        self.ancestors(index)
            .step_by(2)
            .skip(1)
            .all(|node| self.nodes[node].written.matches(hand))
    }

    /// What the player who made this bid has shown so far.
    pub fn evaluate(&self, index: NodeIndex) -> HandEvaluation {
        let opener = self.nodes[index].written.opener_bid;
        let mut own = self.path(index);
        own.retain(|&node| self.nodes[node].written.opener_bid == opener);
        // By bid and not by path, which decides whose count of aces and kings stays (Q13).
        own.sort_by(|&left, &right| self.nodes[left].bid.compare(&self.nodes[right].bid));

        let mut evaluation = HandEvaluation::default();
        for node in own {
            evaluation.narrow(&self.nodes[node].written);
        }
        evaluation
    }

    /// The color the sequence up to this node has settled on.
    pub fn settled_color(&self, index: NodeIndex) -> Option<BidColor> {
        self.ancestors(index).find_map(|node| self.nodes[node].written.output_game_color)
    }

    /// For every bid keeps the variants written for this interjection, or those without any when there are none.
    pub fn filter_by_interjection(&self, nodes: &[NodeIndex], interjection: Option<Bid>) -> Vec<NodeIndex> {
        let mut groups: Vec<(_, Vec<NodeIndex>)> = Vec::new();
        for &index in nodes {
            let code = self.nodes[index].bid.code();
            match groups.iter_mut().find(|(known, _)| *known == code) {
                Some((_, group)) => group.push(index),
                None => groups.push((code, vec![index])),
            }
        }

        let mut kept = Vec::with_capacity(nodes.len());
        for (_, group) in groups {
            let written_for_it = group.iter().any(|&index| self.nodes[index].accepts(interjection));
            kept.extend(group.into_iter().filter(|&index| {
                let node = &self.nodes[index];
                if written_for_it {
                    node.accepts(interjection)
                } else {
                    node.interjections.is_empty()
                }
            }));
        }
        kept
    }

    /// The nodes a sequence of the pair's calls leads to.
    pub fn sequence_heads(&self, sequence: &[Step]) -> Vec<NodeIndex> {
        let mut candidates = [&self.openings[..], &self.defences[..]].concat();
        let mut heads = Vec::new();

        for (index, &step) in sequence.iter().enumerate() {
            if index > 0 {
                candidates = self.next_of(&heads);
            }
            heads = self.matching(&candidates, step);
        }
        heads
    }

    pub fn next_of(&self, nodes: &[NodeIndex]) -> Vec<NodeIndex> {
        nodes.iter().flat_map(|&node| &self.nodes[node].next).copied().collect()
    }

    fn matching(&self, candidates: &[NodeIndex], step: Step) -> Vec<NodeIndex> {
        let wanted = match step {
            Step::Call(made) => made.bid,
            Step::Node(index) => self.nodes[index].bid,
        };
        let same: Vec<_> = candidates
            .iter()
            .copied()
            .filter(|&index| self.nodes[index].bid.accepts(wanted) && !self.nodes[index].written.is_disabled)
            .collect();

        match step {
            Step::Call(made) => self.filter_by_interjection(&same, made.interjection),
            Step::Node(index) if self.nodes[index].interjections.is_empty() => {
                let single = self.nodes[index].written.interjection.as_ref().map(json::PlainBid::bid);
                self.filter_by_interjection(&same, single)
            }
            // A node names several interjections. Whatever any of them leads to is where such an auction could be.
            Step::Node(index) => {
                let mut found = Vec::new();
                for &interjection in &self.nodes[index].interjections {
                    for node in self.filter_by_interjection(&same, Some(interjection)) {
                        if !found.contains(&node) {
                            found.push(node);
                        }
                    }
                }
                found
            }
        }
    }

    /// Bids of a convention that can be reached. Names are compared by their letters and digits.
    pub fn convention_bids(&self, name: &str) -> Vec<NodeIndex> {
        let key = convention_key(name);
        if key.is_empty() {
            return Vec::new();
        }

        let carries = |node: &Node| {
            node.written
                .convention
                .as_deref()
                .is_some_and(|convention| convention_key(convention) == key)
        };
        (0..self.nodes.len())
            .filter(|&index| carries(&self.nodes[index]) && self.ancestors(index).all(|step| !self.nodes[step].written.is_disabled))
            .collect()
    }
}

fn convention_key(name: &str) -> String {
    // Letters and decimal digits. `is_alphanumeric` would let in characters such as ½.
    name.chars()
        .filter(|character| character.is_alphabetic() || character.is_ascii_digit())
        .flat_map(char::to_lowercase)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::cards::{Card, CardColor, CardValue};
    use crate::system::json::{Figures, Stops};
    use crate::testing::{SEEDS, build, hand, node, seed, seed_json};

    #[test]
    fn node_matches_points_shape_and_honour_counts() {
        let hand = hand("AK742.K83.K9.J64");

        assert!(node("1S").pts("15").s("5+").h("3").d("-2").matches(hand));
        assert!(!node("1S").pts("14").matches(hand));
        assert!(!node("1S").s("6+").matches(hand));
        assert!(node("1S").with(|node| (node.aces, node.kings) = (Some(1), Some(3))).matches(hand));
        assert!(!node("1S").with(|node| node.kings = Some(2)).matches(hand));
    }

    #[test]
    fn node_with_stops_asks_for_at_least_that_many_and_zero_for_none() {
        let hand = hand("AK742.K83.K9.J64");
        for (stops, matches) in [("1", true), ("1.5", false), ("0", false)] {
            assert_eq!(
                matches,
                node("1S").with(|node| node.hearts_stops = Stops::parse(stops)).matches(hand)
            );
        }
        assert!(node("1S").with(|node| node.clubs_stops = Stops::parse("0")).matches(hand));
    }

    #[test]
    fn node_with_figures_requires_and_excludes_cards() {
        let hand = hand("AK742.K83.K9.J64");
        let spade = |value| Card {
            value,
            color: CardColor::Spades,
        };
        let with = |figures: Vec<(Card, bool)>| node("1S").with(|node| node.figures = Some(Figures(figures)));

        assert!(with(vec![(spade(CardValue::Ace), true), (spade(CardValue::Queen), false)]).matches(hand));
        assert!(!with(vec![(spade(CardValue::Ace), false)]).matches(hand));
        assert!(!with(vec![(spade(CardValue::Queen), true)]).matches(hand));
    }

    #[test]
    fn dangling_continuation_is_left_unlinked_and_stays_in_the_dump() {
        let id = Uuid::new_v4();
        let system = build([node("1S").with(|node| node.continuation_node_id = Some(id))], []);
        assert!(system.node(0).next.is_empty());
        assert!(system.dump(false).contains(&id.to_string()));
    }

    #[test]
    fn conventions_are_found_by_letters_and_digits() {
        let named = |name: &str| node("1S").with(|node| node.convention = Some(name.to_string()));
        let hidden = named("Stayman").with(|node| node.is_disabled = true);
        let system = build([named("Cue-bid."), hidden, node("2S")], []);

        assert_eq!(vec![0], system.convention_bids("cue BID"));
        assert!(system.convention_bids("Stayman").is_empty());
        assert!(system.convention_bids(" - ").is_empty());
    }

    #[test]
    fn q13_ace_count_of_a_double_loses_to_the_one_of_an_earlier_bid() {
        let latest = node("X").with(|node| node.aces = Some(2));
        let system = build([node("1C").with(|node| node.aces = Some(1)).next([node("1H").next([latest])])], []);
        assert_eq!(Some(1), system.evaluate(2).aces);
    }

    #[test]
    fn seed_comes_back_as_it_was_loaded() {
        for name in SEEDS {
            let json = seed_json(name);
            let system = System::load(&json).unwrap();
            assert_eq!(name, system.name());
            assert!(json == system.dump(true), "{name}");
            assert!(json == System::load(&system.dump(false)).unwrap().dump(true), "{name}");
        }
    }

    #[test]
    fn stored_marks_of_a_bid_come_back_in_the_dump() {
        let explained = node("1S").pts("12+").with(|node| node.explanation = Some("own words".to_string()));
        let json = build([explained], []).dump(false);
        assert!(json.contains(r#""explanation":"own words""#));
        assert!(json.contains(r#""isFromSystem":false"#) && !json.contains(r#""isFromSystem":true"#));
    }

    #[test]
    fn says_what_can_be_practised() {
        let system = seed("WJ Jassem");
        let bid_of = |index: &NodeIndex| system.node(*index).bid.to_string();
        let opening = system.openings().iter().copied().find(|index| bid_of(index) == "1NT").unwrap();
        let id = system.node(opening).written.node_id;

        assert_eq!(Some(opening), system.find_opening(id));
        assert_eq!((None, None), (system.find_defence(id), system.find_opening(Uuid::new_v4())));
        assert!(!system.convention_bids("STAYMAN").is_empty());
        assert!(system.convention_bids(" ").is_empty());
    }

    #[test]
    fn defence_can_be_practised_when_it_answers_named_bids_itself() {
        let defences = [
            node("X").after("1H"),
            node("X"),
            node("X").after("1H").with(|node| node.is_disabled = true),
            node("X").after("1H").with(|node| node.go_to_openings = true),
        ];
        let ids = defences.each_ref().map(|node| node.node_id);
        let system = build([], defences);
        assert_eq!([Some(0), None, None, None], ids.map(|id| system.find_defence(id)));
    }

    #[test]
    fn q11_color_distribution_is_not_checked() {
        let bid = node("1C").with(|node| node.color_distribution = Some("4-4-4-1".to_string()));
        assert!(bid.matches(hand("KQ5.A742.K83.J64")));
    }
}
