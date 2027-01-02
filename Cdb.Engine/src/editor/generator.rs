//! A tree built from rules: openings and defences, and the answers to them. C#: `Bidding/Generator/SystemGenerator.cs`.

use std::collections::HashMap;

use md5::{Digest, Md5};
use serde::Serialize;
use uuid::Uuid;

use super::rule::{RuleBid, RuleBidKind, RuleSection, SuitSet, SystemRule};
use crate::bidding::call::{Bid, BidColor, BidType, DENOMINATIONS};
use crate::cards::CardColor;
use crate::system::json::{BidNode, DEFENCES, OPENINGS, PlainBid, Root, Stops, SystemDocument, dump};
use crate::system::range::NumberRange;

/// The highest opening and interjection of the opponents worth preparing for.
const MAX_CONTEXT_LEVEL: i32 = 3;

/// A bid changed both by hand and by the rules.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Conflict {
    pub node_id: Uuid,
    pub path: String,
}

#[derive(Clone, Copy)]
struct Context {
    parent: Uuid,
    opener: bool,
    last: Option<Bid>,
    partner: Option<Bid>,
    opponent: Option<Bid>,
    previous: Option<Bid>,
}

/// The same rules always give the same tree, ids included, which is how changes made by hand are told apart.
pub fn generate(name: &str, rules: Vec<SystemRule>) -> SystemDocument {
    let mut ordered: Vec<&SystemRule> = rules.iter().collect();
    ordered.sort_by_key(|rule| rule.priority);
    let of_section = |section| ordered.iter().copied().filter(move |rule| rule.section == section);

    let first = Context {
        parent: Uuid::nil(),
        opener: true,
        last: None,
        partner: None,
        opponent: None,
        previous: None,
    };
    let mut openings = nodes(of_section(RuleSection::Opening), first, None);
    for node in &mut openings {
        node.next_bids = responses(&ordered, node, None);
    }

    let mut defences = Vec::new();
    for opening in candidates(None, false) {
        let context = Context {
            parent: identity(&opening.to_string()),
            last: Some(opening),
            opponent: Some(opening),
            previous: Some(opening),
            ..first
        };
        let answering = of_section(RuleSection::Defence).filter(|rule| matches(rule.after.as_ref(), opening));
        for mut node in nodes(answering, context, Some(opening)) {
            node.next_bids = responses(&ordered, &node, Some(opening));
            defences.push(node);
        }
    }

    let root = |name: &str, bids| Root {
        name: Some(name.to_string()),
        bids: sorted(bids),
    };
    let roots = vec![root(OPENINGS, openings), root(DEFENCES, compact(defences))];
    SystemDocument {
        system_name: name.to_string(),
        roots,
        generator: Some(rules),
        details: None,
    }
}

/// Builds the tree from new rules and keeps what was changed by hand, unless the new rules change the very same bid.
pub fn regenerate(current: &SystemDocument, rules: Vec<SystemRule>) -> (SystemDocument, Vec<Conflict>) {
    let previous_tree = generate(&current.system_name, current.generator.clone().unwrap_or_default());
    let mut result = generate(&current.system_name, rules);
    result.details = current.details.clone();
    let next_tree = result.clone();

    let changes = Changes {
        previous: Index::new(&previous_tree),
        next: Index::new(&next_tree),
        own: Index::new(current),
    };
    let both = changes
        .previous
        .order
        .iter()
        .filter(|id| changes.by_hand(**id) && changes.by_rules(**id));
    let mut conflicts: Vec<_> = both
        .filter_map(|&id| changes.own.conflict(id).or_else(|| changes.previous.conflict(id)))
        .collect();

    let mut added = Vec::new();
    for root in current.roots.iter().filter(|root| is_generated(root)) {
        collect_added(root.name.as_deref(), None, &root.bids, &changes.previous, &mut added);
    }

    for root in &mut result.roots {
        let bids = std::mem::take(&mut root.bids);
        root.bids = merge(root.name.as_deref(), None, bids, &changes, &added);
    }

    let remaining = Index::new(&result);
    let orphans = added
        .iter()
        .filter(|bid| bid.parent.is_some_and(|parent| !remaining.entries.contains_key(&parent)));
    conflicts.extend(orphans.filter_map(|bid| changes.own.conflict(bid.node.node_id)));

    result
        .roots
        .extend(current.roots.iter().filter(|root| !is_generated(root)).cloned());
    (result, conflicts)
}

fn responses(rules: &[&SystemRule], partner: &BidNode, opponent_opening: Option<Bid>) -> Vec<BidNode> {
    let bid = partner.bid();
    let last = if bid.is_submit() { Some(bid) } else { opponent_opening };
    let of_section = |section| {
        let applicable = rules.iter().copied().filter(move |rule| rule.section == section);
        applicable.filter(move |rule| rule.after_defence == opponent_opening.is_some() && matches(rule.after.as_ref(), bid))
    };

    let plain = Context {
        parent: partner.node_id,
        opener: false,
        last,
        partner: Some(bid),
        opponent: opponent_opening,
        previous: None,
    };

    let mut interjected = Vec::new();
    for interjection in candidates(last, bid.is_submit()) {
        let mut context = Context {
            previous: Some(interjection),
            ..plain
        };
        if interjection.is_submit() {
            context.last = Some(interjection);
            context.opponent = Some(interjection);
        }
        let answering = of_section(RuleSection::InterjectedResponse).filter(|rule| matches(rule.interjection.as_ref(), interjection));
        interjected.extend(nodes(answering, context, Some(interjection)));
    }

    let mut all = compact(interjected);
    all.extend(nodes(of_section(RuleSection::Response), plain, None));
    sorted(all)
}

fn nodes<'a>(rules: impl Iterator<Item = &'a SystemRule>, context: Context, interjection: Option<Bid>) -> Vec<BidNode> {
    let bids = rules.flat_map(|rule| expand(&rule.bid, &context).into_iter().map(move |bid| (rule, bid)));
    bids.map(|(rule, bid)| create(rule, bid, &context, interjection)).collect()
}

fn expand(pattern: &RuleBid, context: &Context) -> Vec<Bid> {
    let partner = suit_of(context.partner);
    let legal = |level: i32, color: BidColor| {
        (lowest(context.last, color)..=7)
            .contains(&level)
            .then(|| Bid::submit(level, color))
    };

    match pattern.kind {
        RuleBidKind::Suit => {
            let free = |suit: &CardColor| Some(*suit) != partner && Some(*suit) != suit_of(context.opponent);
            let suits = CardColor::ALL
                .iter()
                .copied()
                .filter(|&suit| in_set(pattern.suits, suit))
                .filter(free);
            suits
                .filter_map(|suit| {
                    let lowest = lowest(context.last, suit.into());
                    let level = pattern.level.unwrap_or(lowest + i32::from(pattern.jump));
                    // A level that is not the lowest one has to be asked for as a jump.
                    legal(level, suit.into()).filter(|_| pattern.jump == (level > lowest))
                })
                .collect()
        }
        RuleBidKind::NoTrump => {
            let level = pattern.level.unwrap_or_else(|| lowest(context.last, BidColor::NoTrump));
            legal(level, BidColor::NoTrump).into_iter().collect()
        }
        RuleBidKind::Raise => {
            let raise = partner
                .map(BidColor::from)
                .and_then(|color| legal(pattern.level.unwrap_or(color.game_level()), color));
            raise.into_iter().collect()
        }
        RuleBidKind::Double if context.previous.is_some_and(Bid::is_submit) => vec![Bid::DOUBLE],
        RuleBidKind::Redouble if context.previous == Some(Bid::DOUBLE) => vec![Bid::REDOUBLE],
        RuleBidKind::Double | RuleBidKind::Redouble => Vec::new(),
    }
}

fn create(rule: &SystemRule, bid: Bid, context: &Context, interjection: Option<Bid>) -> BidNode {
    let (own, partner, opponent) = (suit_of(Some(bid)), suit_of(context.partner), suit_of(context.opponent));

    let range = |suit: CardColor| {
        let about = |other: Option<CardColor>, range: Option<NumberRange>| range.filter(|_| other == Some(suit));
        let own = about(own, rule.bid_suit_range);
        let given = own
            .or(about(partner, rule.partner_suit_range))
            .or(about(opponent, rule.opponent_suit_range));
        // An empty range counts as given up to here, and hides the general one.
        without_empty(given.or(rule.other_suits_range))
    };
    let stops = |suit: CardColor| rule.opponent_stops.clone().filter(|_| opponent == Some(suit));

    let parts = [
        context.parent.to_string(),
        rule.rule_id.to_string(),
        bid.to_string(),
        interjection.map_or(String::new(), |interjection| interjection.to_string()),
    ];
    let higher_first = if rule.higher_first && own.is_some() {
        4 - bid.color as i32
    } else {
        0
    };

    let mut node = BidNode {
        node_id: identity(&parts.join("|")),
        kind: bid.kind,
        color: bid.color,
        value: bid.level,
        opener_bid: context.opener,
        priority: rule.priority.wrapping_mul(10).wrapping_add(higher_first),
        points_range: without_empty(rule.points_range),
        spades_card_range: range(CardColor::Spades),
        hearts_card_range: range(CardColor::Hearts),
        diamonds_card_range: range(CardColor::Diamonds),
        clubs_card_range: range(CardColor::Clubs),
        spades_stops: stops(CardColor::Spades),
        hearts_stops: stops(CardColor::Hearts),
        diamonds_stops: stops(CardColor::Diamonds),
        clubs_stops: stops(CardColor::Clubs),
        one_round_forcing: rule.one_round_forcing,
        game_forcing: rule.game_forcing,
        sign_off: rule.sign_off,
        output_game_color: (rule.settles_color && bid.is_submit()).then_some(bid.color),
        interjections: interjection.map(PlainBid::from).into_iter().collect(),
        ..Default::default()
    };
    node.condition = Some(describe(rule, &node, own, opponent));
    node
}

fn describe(rule: &SystemRule, node: &BidNode, own: Option<CardColor>, opponent: Option<CardColor>) -> String {
    let genitive = |suit: CardColor| ["trefli", "kar", "kierów", "pików"][suit as usize];
    if let Some(text) = rule.condition.as_deref().filter(|text| !text.trim().is_empty()) {
        return text.replace("{kolor}", own.map_or("", genitive));
    }

    let mut parts = Vec::new();
    if let Some(points) = node.points_range {
        parts.push(format!("{} PC", describe_range(points)));
    }

    let at_most_four = |range: NumberRange| range.upper == Some(4) && range.lower.unwrap_or(0) == 0;
    if CardColor::ALL.iter().all(|&suit| node.suit_range(suit).is_some_and(at_most_four)) {
        parts.push("brak piątki".to_string());
    } else {
        let given = CardColor::ALL.iter().rev().filter_map(|&suit| Some((suit, node.suit_range(suit)?)));
        parts.extend(given.map(|(suit, range)| format!("{} {}", describe_range(range), genitive(suit))));
    }

    if let (Some(stops), Some(suit)) = (&rule.opponent_stops, opponent) {
        let holding = if stops.number() == 0.0 { "bez zatrzymania" } else { "zatrzymanie" };
        parts.push(format!(
            "{holding} w {}",
            ["treflach", "karach", "kierach", "pikach"][suit as usize]
        ));
    }
    if rule.game_forcing {
        parts.push("forsujące do końcówki".to_string());
    } else if rule.one_round_forcing {
        parts.push("forsujące".to_string());
    }
    if rule.sign_off {
        parts.push("do gry".to_string());
    }

    let text = parts.join(", ");
    let mut characters = text.chars();
    match characters.next() {
        Some(first) => format!("{}{}.", first.to_uppercase(), characters.as_str()),
        None => String::new(),
    }
}

fn describe_range(range: NumberRange) -> String {
    let lower = range.lower.unwrap_or(0);
    match range.upper {
        None => format!("{lower}+"),
        Some(upper) if range.lower == range.upper => format!("dokładnie {upper}"),
        Some(upper) => format!("{lower}-{upper}"),
    }
}

/// Calls of the opponents worth preparing for.
fn candidates(last: Option<Bid>, with_double: bool) -> Vec<Bid> {
    let bids = (1..=MAX_CONTEXT_LEVEL).flat_map(|level| DENOMINATIONS.map(|color| (level, color)));
    let over = bids
        .filter(|&(level, color)| level >= lowest(last, color))
        .map(|(level, color)| Bid::submit(level, color));
    over.chain(with_double.then_some(Bid::DOUBLE)).collect()
}

fn matches(pattern: Option<&RuleBid>, bid: Bid) -> bool {
    let Some(pattern) = pattern else {
        return true;
    };
    let on_level = pattern.level.is_none() || pattern.level == bid.level;
    match pattern.kind {
        RuleBidKind::Suit => on_level && suit_of(Some(bid)).is_some_and(|suit| in_set(pattern.suits, suit)),
        RuleBidKind::NoTrump => on_level && bid.is_submit() && bid.color == BidColor::NoTrump,
        RuleBidKind::Double => bid.kind == BidType::Double,
        RuleBidKind::Redouble => bid.kind == BidType::Redouble,
        RuleBidKind::Raise => false,
    }
}

fn in_set(set: SuitSet, suit: CardColor) -> bool {
    match set {
        SuitSet::Any => true,
        SuitSet::Majors => suit.is_major(),
        SuitSet::Minors => !suit.is_major(),
        SuitSet::Clubs => suit == CardColor::Clubs,
        SuitSet::Diamonds => suit == CardColor::Diamonds,
        SuitSet::Hearts => suit == CardColor::Hearts,
        SuitSet::Spades => suit == CardColor::Spades,
    }
}

fn lowest(last: Option<Bid>, color: BidColor) -> i32 {
    last.map_or(1, |last| {
        last.level.map_or(1, |level| if color > last.color { level } else { level + 1 })
    })
}

fn suit_of(bid: Option<Bid>) -> Option<CardColor> {
    bid.filter(|bid| bid.is_submit())?.color.suit()
}

fn without_empty(range: Option<NumberRange>) -> Option<NumberRange> {
    range.filter(|range| *range != NumberRange::default())
}

/// Bids that differ in nothing but the interjection, with everything under them, become one that lists the interjections.
fn compact(nodes: Vec<BidNode>) -> Vec<BidNode> {
    let mut places: HashMap<String, usize> = HashMap::new();
    let mut compacted: Vec<BidNode> = Vec::new();
    for node in nodes {
        let key = content(&node) + &children(&node);
        match places.get(&key) {
            Some(&place) => compacted[place].interjections.extend(node.interjections),
            None => {
                places.insert(key, compacted.len());
                compacted.push(node);
            }
        }
    }
    compacted
}

fn children(node: &BidNode) -> String {
    let written = node.next_bids.iter().map(|child| fingerprint(child) + &children(child));
    format!("[{}]", written.collect::<Vec<_>>().join(";"))
}

fn sorted(mut nodes: Vec<BidNode>) -> Vec<BidNode> {
    nodes.sort_by(|left, right| {
        let plain = |node: &BidNode| node.interjections.is_empty();
        let by_bid = || left.bid().compare(&right.bid());
        plain(left)
            .cmp(&plain(right))
            .then_with(by_bid)
            .then(left.priority.cmp(&right.priority))
    });
    nodes
}

fn identity(text: &str) -> Uuid {
    // `Guid(byte[])` of .NET reads the first three fields as little-endian.
    Uuid::from_bytes_le(Md5::digest(text.as_bytes()).into())
}

/// What a bid says, without its place in the tree, its interjections and the marks of an engine.
fn content(node: &BidNode) -> String {
    let text = |text: &Option<String>| text.clone().filter(|text| !text.is_empty());
    let stops = |stops: &Option<Stops>| {
        let number = (stops.as_ref()?.number() * 100.0).round() / 100.0;
        Stops::parse(&number.to_string())
    };

    let said = BidNode {
        node_id: Uuid::nil(),
        description: text(&node.description),
        condition: text(&node.condition),
        convention: text(&node.convention),
        color_distribution: text(&node.color_distribution),
        points_range: without_empty(node.points_range),
        spades_card_range: without_empty(node.spades_card_range),
        hearts_card_range: without_empty(node.hearts_card_range),
        diamonds_card_range: without_empty(node.diamonds_card_range),
        clubs_card_range: without_empty(node.clubs_card_range),
        spades_stops: stops(&node.spades_stops),
        hearts_stops: stops(&node.hearts_stops),
        diamonds_stops: stops(&node.diamonds_stops),
        clubs_stops: stops(&node.clubs_stops),
        figures: node.figures.clone().filter(|figures| !figures.0.is_empty()),
        interjections: Vec::new(),
        next_bids: Vec::new(),
        realized_goal: Default::default(),
        ai_source: None,
        interjection: None,
        is_from_system: false,
        explanation: None,
        ..*node
    };
    dump(&said, false)
}

fn fingerprint(node: &BidNode) -> String {
    let mut interjections: Vec<_> = node
        .interjections
        .iter()
        .map(|interjection| interjection.bid().to_string())
        .collect();
    interjections.sort();
    format!("{}|{}", content(node), interjections.join(","))
}

fn is_generated(root: &Root) -> bool {
    matches!(root.name.as_deref(), Some(OPENINGS | DEFENCES))
}

/// The generated part of a tree by node id. The first of nodes with the same id counts.
struct Index<'a> {
    order: Vec<Uuid>,
    entries: HashMap<Uuid, Entry<'a>>,
}

struct Entry<'a> {
    node: &'a BidNode,
    fingerprint: String,
    path: String,
}

impl<'a> Index<'a> {
    fn new(system: &'a SystemDocument) -> Index<'a> {
        let mut index = Index {
            order: Vec::new(),
            entries: HashMap::new(),
        };
        for root in system.roots.iter().filter(|root| is_generated(root)) {
            index.add("", &root.bids);
        }
        index
    }

    fn add(&mut self, above: &str, nodes: &'a [BidNode]) {
        for node in nodes {
            let interjections: Vec<_> = node
                .interjections
                .iter()
                .map(|interjection| interjection.bid().to_string())
                .collect();
            let before = if interjections.is_empty() {
                String::new()
            } else {
                format!("({}) ", interjections.join("/"))
            };
            let path = format!("{above}{before}{}", node.bid());

            self.add_below(&path, node);
        }
    }

    fn add_below(&mut self, path: &str, node: &'a BidNode) {
        if !self.entries.contains_key(&node.node_id) {
            self.order.push(node.node_id);
            let entry = Entry {
                node,
                fingerprint: fingerprint(node),
                path: path.to_string(),
            };
            self.entries.insert(node.node_id, entry);
        }
        self.add(&format!("{path} "), &node.next_bids);
    }

    fn fingerprint(&self, id: Uuid) -> Option<&str> {
        self.entries.get(&id).map(|entry| entry.fingerprint.as_str())
    }

    fn conflict(&self, id: Uuid) -> Option<Conflict> {
        let path = self.entries.get(&id)?.path.clone();
        Some(Conflict { node_id: id, path })
    }
}

/// The tree of the old rules, that of the new ones, and what the author made of the old one.
struct Changes<'a> {
    previous: Index<'a>,
    next: Index<'a>,
    own: Index<'a>,
}

impl Changes<'_> {
    fn by_hand(&self, id: Uuid) -> bool {
        let before = self.previous.fingerprint(id);
        before.is_some() && before != self.own.fingerprint(id)
    }

    fn by_rules(&self, id: Uuid) -> bool {
        self.previous.fingerprint(id) != self.next.fingerprint(id)
    }
}

/// A bid the author added, with everything under it.
struct Added<'a> {
    root: Option<&'a str>,
    parent: Option<Uuid>,
    node: &'a BidNode,
}

fn collect_added<'a>(root: Option<&'a str>, parent: Option<Uuid>, nodes: &'a [BidNode], generated: &Index, added: &mut Vec<Added<'a>>) {
    for node in nodes {
        if generated.entries.contains_key(&node.node_id) {
            collect_added(root, Some(node.node_id), &node.next_bids, generated, added);
        } else {
            added.push(Added { root, parent, node });
        }
    }
}

fn merge(root: Option<&str>, parent: Option<Uuid>, nodes: Vec<BidNode>, changes: &Changes, added: &[Added]) -> Vec<BidNode> {
    let mut merged = Vec::new();
    for mut node in nodes {
        let id = node.node_id;
        let next_bids = std::mem::take(&mut node.next_bids);
        if changes.by_hand(id) && !changes.by_rules(id) {
            match changes.own.entries.get(&id) {
                Some(mine) => node = mine.node.clone(),
                // Deleted by hand, with everything that was under it.
                None => continue,
            }
        }
        node.next_bids = merge(root, Some(id), next_bids, changes, added);
        merged.push(node);
    }

    let here = added.iter().filter(|bid| bid.root == root && bid.parent == parent);
    merged.extend(here.map(|bid| bid.node.clone()));
    merged
}

#[cfg(test)]
mod tests;
