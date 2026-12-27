//! Contradictions inside a tree. C#: `Bidding/Validation/TreeValidator.cs`.

use serde::Serialize;
use uuid::Uuid;

use super::condition::{read_points, read_suit_lengths};
use crate::bidding::call::{BidColor, BidType};
use crate::cards::CardColor;
use crate::numbered::numbered;
use crate::system::json::{BidNode, SystemDocument};
use crate::system::range::NumberRange;

const MAX_POINTS: i32 = 40;
const MAX_CARDS: i32 = 13;

numbered!(Severity { Info, Warning, Error });

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Issue {
    pub severity: Severity,
    pub message: String,
    pub path: String,
    pub node_id: Uuid,
    /// The conventions on the way to the bid.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub convention_context: Option<String>,
    /// Set when the text is right and a range is missing what it says.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repair: Option<RangeRepair>,
    /// The text as it should be, set when it says less than the bidding implies.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub condition_repair: Option<String>,
}

/// The one bound to write. The names are those of the document.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
pub struct RangeRepair {
    pub field: &'static str,
    pub bound: &'static str,
    pub value: i32,
}

pub fn validate(system: &SystemDocument) -> Vec<Issue> {
    let mut issues = Vec::new();
    for root in &system.roots {
        let name = root.name.as_deref().filter(|name| !name.trim().is_empty()).unwrap_or("<root>");
        for bid in &root.bids {
            let mut visit = Visit {
                bid,
                path: format!("{name} > {}", label(bid)),
                conventions: Vec::new(),
                issues: &mut issues,
            };
            visit.subtree(None, Partnership::default());
        }
    }
    issues
}

/// What each partner has shown so far, the opener first.
#[derive(Clone, Copy, Default)]
struct Partnership([Shown; 2]);

#[derive(Clone, Copy)]
struct Shown {
    points: NumberRange,
    suits: [NumberRange; 4],
}

impl Default for Shown {
    fn default() -> Self {
        Shown {
            points: NumberRange::new(0, MAX_POINTS),
            suits: [NumberRange::new(0, MAX_CARDS); 4],
        }
    }
}

struct Visit<'a> {
    bid: &'a BidNode,
    path: String,
    conventions: Vec<String>,
    issues: &'a mut Vec<Issue>,
}

impl Visit<'_> {
    fn subtree(&mut self, parent: Option<&BidNode>, mut shown: Partnership) {
        let bid = self.bid;
        if let Some(convention) = bid.convention.as_deref().map(str::trim).filter(|name| !name.is_empty()) {
            self.conventions.push(format!("{}: {convention}", label(bid)));
        }

        if parent.is_some_and(|parent| parent.opener_bid == bid.opener_bid) {
            self.report("Nieprawidłowa kolejność graczy: odzywka należy do tego samego gracza co jej rodzic.".to_string());
        }
        self.check_ranges();
        if self.follow(&mut shown).is_none() {
            return;
        }

        for child in &bid.next_bids {
            let mut visit = Visit {
                bid: child,
                path: format!("{} > {}", self.path, label(child)),
                conventions: self.conventions.clone(),
                issues: self.issues,
            };
            visit.subtree(Some(bid), shown);
        }
    }

    /// Adds what the bid shows. None when no hands can bid like this, and then nothing under the bid is worth checking.
    fn follow(&mut self, shown: &mut Partnership) -> Option<()> {
        let bid = self.bid;
        let player = usize::from(!bid.opener_bid);
        let role = role(player);

        let points = &mut shown.0[player].points;
        let so_far = *points;
        if !intersect(points, bid.points_range) {
            let wanted = bid.points_range.unwrap_or_default();
            self.report(format!(
                "Odzywka niemożliwa przez ograniczenia punktowe ({role}). Warunek: {wanted}, dotychczas: {so_far}."
            ));
            return None;
        }
        self.check_written_points(*points);

        for &color in CardColor::ALL {
            let suit = &mut shown.0[player].suits[color as usize];
            let so_far = *suit;
            if !intersect(suit, bid.suit_range(color)) {
                let (name, wanted) = (suit_name(color), bid.suit_range(color).unwrap_or_default());
                self.report(format!(
                    "Odzywka niemożliwa przez długość koloru ({role}), {name}. Warunek: {wanted}, dotychczas: {so_far}."
                ));
                return None;
            }
        }
        self.check_written_suits(&shown.0[player]);
        self.check_totals(shown)
    }

    fn check_ranges(&mut self) {
        let ranges = [
            ("Zakres punktów", self.bid.points_range, MAX_POINTS),
            ("Układ trefli", self.bid.clubs_card_range, MAX_CARDS),
            ("Układ kar", self.bid.diamonds_card_range, MAX_CARDS),
            ("Układ kierów", self.bid.hearts_card_range, MAX_CARDS),
            ("Układ pików", self.bid.spades_card_range, MAX_CARDS),
        ];
        for (name, range, max) in ranges {
            let NumberRange { lower, upper } = range.unwrap_or_default();
            if let (Some(lower), Some(upper)) = (lower, upper)
                && lower > upper
            {
                self.report(format!("{name}: dolny limit ({lower}) jest większy od górnego ({upper})."));
            }
            for (side, bound) in [("dolny", lower), ("górny", upper)] {
                if let Some(bound) = bound.filter(|bound| !(0..=max).contains(bound)) {
                    self.report(format!(
                        "{name}: {side} limit ({bound}) jest poza dopuszczalnym przedziałem [0, {max}]."
                    ));
                }
            }
        }
    }

    /// A text tighter than the ranges is a promise they failed to record. A looser one cannot be met, since an earlier bid of the same
    /// player has said more, so there the text is what has to change.
    fn check_written_points(&mut self, known: NumberRange) {
        let text = self.bid.condition.as_deref().unwrap_or_default();
        let Some((written, place)) = read_points(text) else {
            return;
        };

        let mut check = |side, bound: &'static str, written: Option<i32>, known_bound: Option<i32>, tighter: fn(i32, i32) -> bool, open| {
            let Some(value) = written.filter(|_| written != known_bound) else {
                return;
            };
            let field = "pointsRange";
            let repair = tighter(value, known_bound.unwrap_or(open)).then_some(RangeRepair { field, bound, value });
            let rewritten = if repair.is_none() { rewrite(text, &place, known) } else { None };
            let message = format!("Znaczenie podaje {side} limit {value} PC, ale z dotychczasowej licytacji wynika {known}.");
            self.report_repairable(message, repair, rewritten);
        };
        check("dolny", "lower", written.lower, known.lower, |written, known| written > known, 0);
        check(
            "górny",
            "upper",
            written.upper,
            known.upper,
            |written, known| written < known,
            MAX_POINTS,
        );
    }

    /// Only a text that promises more than the ranges matters, because the engine reads the ranges alone.
    fn check_written_suits(&mut self, shown: &Shown) {
        for (color, written) in read_suit_lengths(self.bid.condition.as_deref().unwrap_or_default()) {
            let known = shown.suits[color as usize];
            let lower = written.lower.filter(|&lower| lower > known.lower.unwrap_or(0));
            let upper = written.upper.filter(|&upper| upper < known.upper.unwrap_or(MAX_CARDS));

            for (words, bound, value) in [("co najmniej", "lower", lower), ("najwyżej", "upper", upper)] {
                if let Some(value) = value {
                    let field = ["clubsCardRange", "diamondsCardRange", "heartsCardRange", "spadesCardRange"][color as usize];
                    let name = suit_name(color);
                    let message = format!("Znaczenie obiecuje {words} {value} kart w kolorze {name}, ale z zakresów wynika tylko {known}.");
                    self.report_repairable(message, Some(RangeRepair { field, bound, value }), None);
                }
            }
        }
    }

    fn check_totals(&mut self, Partnership(players): &Partnership) -> Option<()> {
        let least = |range: NumberRange| range.lower.unwrap_or(0);
        let [opener, responder] = players;

        for (index, player) in players.iter().enumerate() {
            let sum: i32 = player.suits.iter().map(|&suit| least(suit)).sum();
            if sum > MAX_CARDS {
                let suits = CardColor::ALL
                    .iter()
                    .map(|&color| format!("{} {}", suit_name(color), player.suits[color as usize]));
                let (role, details) = (role(index), suits.collect::<Vec<_>>().join(", "));
                self.report(format!(
                    "Ręka niemożliwa ({role}): minimalne długości kolorów sumują się do {sum}, a ręka ma {MAX_CARDS} kart. {details}."
                ));
                return None;
            }
        }

        let sum = least(opener.points) + least(responder.points);
        if sum > MAX_POINTS {
            self.report(format!(
                "Punkty pary niemożliwe: minimalna suma {sum} przekracza {MAX_POINTS}. Otwierający {}, odpowiadający {}.",
                opener.points, responder.points
            ));
            return None;
        }

        for &color in CardColor::ALL {
            let (opener, responder) = (opener.suits[color as usize], responder.suits[color as usize]);
            let sum = least(opener) + least(responder);
            if sum > MAX_CARDS {
                let name = suit_name(color);
                self.report(format!(
                    "Długość koloru {name} u pary niemożliwa: minimalna suma {sum} przekracza {MAX_CARDS}. Otwierający {opener}, odpowiadający {responder}."
                ));
                return None;
            }
        }
        Some(())
    }

    fn report(&mut self, message: String) {
        self.report_repairable(message, None, None);
    }

    fn report_repairable(&mut self, message: String, repair: Option<RangeRepair>, condition_repair: Option<String>) {
        self.issues.push(Issue {
            severity: Severity::Error,
            message,
            path: self.path.clone(),
            node_id: self.bid.node_id,
            convention_context: (!self.conventions.is_empty()).then(|| self.conventions.join(" | ")),
            repair,
            condition_repair,
        });
    }
}

/// False when nothing is left.
fn intersect(range: &mut NumberRange, constraint: Option<NumberRange>) -> bool {
    let constraint = constraint.filter(|constraint| *constraint != NumberRange::default());
    range.narrow(constraint);
    constraint.is_none() || !matches!((range.lower, range.upper), (Some(lower), Some(upper)) if lower > upper)
}

/// The text with its points replaced, or none when that changes nothing.
fn rewrite(text: &str, place: &std::ops::Range<usize>, points: NumberRange) -> Option<String> {
    let points = match (points.lower, points.upper) {
        (Some(lower), Some(upper)) => format!("{lower}-{upper} PC"),
        (Some(lower), None) => format!("{lower}+ PC"),
        (None, Some(upper)) => format!("Poniżej {upper} PC"),
        (None, None) => return None,
    };
    let rewritten = format!("{}{points}{}", &text[..place.start], &text[place.end..]);
    (rewritten != text).then_some(rewritten)
}

/// The suits here are the filled symbols, unlike in the labels of calls.
fn label(bid: &BidNode) -> String {
    let code = match (bid.kind, bid.color) {
        (BidType::Pass, _) => "Pass",
        (BidType::Double, _) => "X",
        (BidType::Redouble, _) => "XX",
        (BidType::Submit, BidColor::Clubs) => "♣",
        (BidType::Submit, BidColor::Diamonds) => "♦",
        (BidType::Submit, BidColor::Hearts) => "♥",
        (BidType::Submit, BidColor::Spades) => "♠",
        (BidType::Submit, BidColor::NoTrump) => "NT",
        (BidType::Submit, BidColor::NoColor) => "",
    };
    match bid.value {
        Some(level) => format!("{level}{code}"),
        None if code.is_empty() => "<bid>".to_string(),
        None => code.to_string(),
    }
}

fn suit_name(color: CardColor) -> &'static str {
    ["trefle", "kara", "kiery", "piki"][color as usize]
}

fn role(player: usize) -> &'static str {
    ["otwierający", "odpowiadający"][player]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::system::json::{DEFENCES, OPENINGS, Root, read};
    use crate::testing::*;

    fn issues(opening: TestNode) -> Vec<Issue> {
        validate(&document(vec![(OPENINGS, vec![opening]), (DEFENCES, vec![])]))
    }

    fn messages(opening: TestNode) -> Vec<String> {
        issues(opening).into_iter().map(|issue| issue.message).collect()
    }

    /// A bid that says something in words and nothing in its ranges.
    fn told(call: &str, text: &str) -> TestNode {
        let text = text.to_string();
        node(call).with(|node| node.condition = Some(text))
    }

    fn silent(node: &mut BidNode) {
        node.condition = None;
    }

    fn write_repair(repair: Option<RangeRepair>) -> String {
        repair.map_or(String::new(), |repair| {
            format!("{} {} {}", repair.field, repair.bound, repair.value)
        })
    }

    #[test]
    fn seeds_have_the_recorded_issues() {
        for name in SEEDS {
            let issues = validate(&read(&seed_json(name)).unwrap());
            let lines: Vec<_> = issues
                .into_iter()
                .map(|issue| {
                    let (conventions, rewritten) = (
                        issue.convention_context.unwrap_or_default(),
                        issue.condition_repair.unwrap_or_default(),
                    );
                    let repair = write_repair(issue.repair);
                    format!(
                        "{} | {} | {conventions} | {} | {repair} | {rewritten}",
                        issue.path, issue.node_id, issue.message
                    )
                })
                .collect();
            assert_eq!(snapshot(&format!("{name} issues")).lines().collect::<Vec<_>>(), lines, "{name}");
        }
    }

    #[test]
    fn sound_tree_has_no_issues() {
        let raise = node("2H").pts("6-9").h("3+").next([node("4H").pts("16-17")]);
        assert_eq!(Vec::<Issue>::new(), issues(node("1H").pts("12-17").h("5+").next([raise])));
    }

    #[test]
    fn partners_have_to_alternate() {
        let mut system = document(vec![(OPENINGS, vec![node("1H").next([node("2H")])])]);
        system.roots[0].bids[0].next_bids[0].opener_bid = true;

        let issues = validate(&system);
        assert_eq!(1, issues.len());
        assert_eq!(
            "Nieprawidłowa kolejność graczy: odzywka należy do tego samego gracza co jej rodzic.",
            issues[0].message
        );
        assert_eq!("Otwarcia > 1♥ > 2♥", issues[0].path);
    }

    #[test]
    fn impossible_ranges_are_reported_one_by_one() {
        let upside_down = [
            "Zakres punktów: dolny limit (15) jest większy od górnego (12).",
            "Odzywka niemożliwa przez ograniczenia punktowe (otwierający). Warunek: 15-12, dotychczas: 0-40.",
        ];
        assert_eq!(upside_down.to_vec(), messages(node("1C").pts("15-12")));

        let outside = [
            "Zakres punktów: górny limit (41) jest poza dopuszczalnym przedziałem [0, 40].",
            "Układ trefli: górny limit (14) jest poza dopuszczalnym przedziałem [0, 13].",
            "Układ pików: dolny limit (14) jest poza dopuszczalnym przedziałem [0, 13].",
            "Odzywka niemożliwa przez długość koloru (otwierający), piki. Warunek: 14+, dotychczas: 0-13.",
        ];
        assert_eq!(outside.to_vec(), messages(node("1C").pts("12-41").s("14+").c("3-14")));
    }

    #[test]
    fn later_bid_cannot_contradict_an_earlier_one_of_the_same_player() {
        let below = node("1H").pts("15+").next([node("1S").pts("50+")]);
        assert_eq!(
            vec!["Odzywka niemożliwa przez ograniczenia punktowe (otwierający). Warunek: 15+, dotychczas: 12-14."],
            messages(node("1C").pts("12-14").next([node("1D").pts("15+").next([below])]))
        );

        let rebid = node("1S").next([node("2H").h("4+")]);
        assert_eq!(
            vec!["Odzywka niemożliwa przez długość koloru (odpowiadający), kiery. Warunek: 4+, dotychczas: 0-3."],
            messages(node("1C").next([node("1D").h("-3").next([rebid])]))
        );
    }

    #[test]
    fn hands_and_pairs_have_only_so_much() {
        assert_eq!(
            vec![
                "Ręka niemożliwa (otwierający): minimalne długości kolorów sumują się do 14, a ręka ma 13 kart. trefle 0-13, kara 0-13, kiery 7-13, piki 7-13."
            ],
            messages(node("1C").s("7+").next([node("1D").next([node("1H").h("7+")])]))
        );
        assert_eq!(
            vec!["Punkty pary niemożliwe: minimalna suma 41 przekracza 40. Otwierający 21-40, odpowiadający 20-40."],
            messages(node("1C").pts("21+").next([node("1D").pts("20+")]))
        );
        assert_eq!(
            vec!["Długość koloru piki u pary niemożliwa: minimalna suma 14 przekracza 13. Otwierający 7-13, odpowiadający 7-13."],
            messages(node("1S").s("7+").next([node("2S").s("7+")]))
        );
    }

    #[test]
    fn broken_branch_is_not_followed_but_its_siblings_are() {
        let broken = node("1D").pts("41+").next([node("1H").pts("60+")]);
        let sibling = node("1S").next([node("2S").pts("15+")]);
        let mut paths: Vec<_> = issues(node("1C").pts("12-14").next([broken, sibling]))
            .into_iter()
            .map(|issue| issue.path)
            .collect();
        paths.dedup();
        assert_eq!(vec!["Otwarcia > 1♣ > 1♦", "Otwarcia > 1♣ > 1♠ > 2♠"], paths);
    }

    #[test]
    fn what_the_text_says_and_the_ranges_lack_comes_with_a_repair() {
        let cases = [
            ("12-14 PC, układ", "pointsRange lower 12, pointsRange upper 14"),
            ("układ, 12 – 14 pc", "pointsRange lower 12, pointsRange upper 14"),
            ("12—14 PC", "pointsRange lower 12, pointsRange upper 14"),
            ("Poniżej 9 PC", "pointsRange upper 9"),
            ("powyżej 8 PC", "pointsRange lower 8"),
            ("10+ PC", "pointsRange lower 10"),
            ("układ, 10+ PC", ""),
            ("układ, poniżej 9 PC", ""),
            ("12-14 PCX", ""),
            ("forsujące", ""),
            ("", ""),
            ("5+ kierów", "heartsCardRange lower 5"),
            ("5 + KIERÓW", "heartsCardRange lower 5"),
            ("brak 4 pików", "spadesCardRange upper 3"),
            ("dokładnie 3 trefle", "clubsCardRange lower 3, clubsCardRange upper 3"),
            ("dokladnie 0 kar", "diamondsCardRange upper 0"),
            ("4+ kar, brak 6 kar", "diamondsCardRange lower 4, diamondsCardRange upper 5"),
            ("4+ kartowy fit", ""),
            ("brak 4 kart", ""),
            ("kiery 5+", ""),
        ];
        for (text, expected) in cases {
            let repairs: Vec<_> = issues(told("1C", text))
                .into_iter()
                .map(|issue| write_repair(issue.repair))
                .collect();
            assert_eq!(expected, repairs.join(", "), "{text}");
        }
    }

    #[test]
    fn text_looser_than_the_auction_is_rewritten_around_the_points() {
        let rebid = told("1H", "Ładne 10-14 PC, i co z tego");
        let issues = issues(node("1C").pts("12-14").with(silent).next([node("1D").next([rebid])]));

        assert_eq!(1, issues.len());
        assert_eq!(
            "Znaczenie podaje dolny limit 10 PC, ale z dotychczasowej licytacji wynika 12-14.",
            issues[0].message
        );
        assert_eq!(
            (None, Some("Ładne 12-14 PC, i co z tego")),
            (issues[0].repair, issues[0].condition_repair.as_deref())
        );
    }

    #[test]
    fn text_that_is_already_true_stays_silent() {
        let rebid = told("2S", "12-14 PC, 5+ pików");
        assert_eq!(
            0,
            issues(node("1S").pts("12-14").s("5+").with(silent).next([node("2C").next([rebid])])).len()
        );
        assert_eq!(0, issues(told("1S", "5+ pików").s("6+")).len());
    }

    #[test]
    fn issue_names_the_conventions_on_the_way_and_the_node() {
        let named = |name: &str| {
            let name = Some(name.to_string());
            move |node: &mut BidNode| (node.condition, node.convention) = (None, name)
        };
        let broken = node("2H").pts("50+").with(named(" Transfer "));
        let id = broken.node_id;

        let issues = issues(node("1NT").with(named("Słabe BA")).next([node("X").next([broken])]));
        assert!(!issues.is_empty());
        for issue in issues {
            assert_eq!(Some("1NT: Słabe BA | 2♥: Transfer"), issue.convention_context.as_deref());
            assert_eq!(("Otwarcia > 1NT > X > 2♥", id), (issue.path.as_str(), issue.node_id));
        }
    }

    #[test]
    fn every_root_is_checked_with_disabled_bids_and_an_unnamed_root_has_a_stand_in() {
        let disabled = node("1C").pts("50+").with(|node| node.is_disabled = true);
        let mut system = document(vec![(OPENINGS, vec![disabled]), (DEFENCES, vec![node("1D").pts("50+")])]);
        system.roots.push(Root {
            name: None,
            bids: vec![(*node("1H").pts("50+")).clone()],
        });

        let mut paths: Vec<_> = validate(&system).into_iter().map(|issue| issue.path).collect();
        paths.dedup();
        assert_eq!(vec!["Otwarcia > 1♣", "Obrona > 1♦", "<root> > 1♥"], paths);
    }
}
