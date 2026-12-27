//! The cases of `Cdb.Engine.Tests/Editor`. Trees are compared as text, one line per bid: `(interjections) call p:priority`, responses
//! indented.

use super::*;
use crate::system::json::read;
use crate::testing::{self, TestNode, document, node, range, seed_json, snapshot, write};

fn rule(id: u32, section: RuleSection, bid: RuleBid) -> SystemRule {
    SystemRule {
        rule_id: format!("00000000-0000-0000-0000-{id:012}").parse().unwrap(),
        section,
        bid,
        ..Default::default()
    }
}

fn opening(id: u32, bid: RuleBid) -> SystemRule {
    rule(id, RuleSection::Opening, bid)
}

fn suit(suits: SuitSet) -> RuleBid {
    RuleBid {
        suits,
        ..Default::default()
    }
}

fn on_level(level: i32, bid: RuleBid) -> RuleBid {
    RuleBid { level: Some(level), ..bid }
}

fn jump(bid: RuleBid) -> RuleBid {
    RuleBid { jump: true, ..bid }
}

fn kind(kind: RuleBidKind) -> RuleBid {
    RuleBid {
        kind,
        ..Default::default()
    }
}

fn build(rules: impl IntoIterator<Item = SystemRule>) -> SystemDocument {
    generate("Test", rules.into_iter().collect())
}

fn stops(text: &str) -> Option<Stops> {
    Stops::parse(text)
}

fn label(node: &BidNode) -> String {
    let interjections: Vec<_> = node.interjections.iter().map(|bid| write(bid.bid())).collect();
    let before = if interjections.is_empty() {
        String::new()
    } else {
        format!("({}) ", interjections.join("/"))
    };
    before + &write(node.bid())
}

/// Every bid with the labels on the way to it.
fn all(system: &SystemDocument) -> Vec<(Vec<String>, &BidNode)> {
    fn add<'a>(above: &[String], nodes: &'a [BidNode], found: &mut Vec<(Vec<String>, &'a BidNode)>) {
        for node in nodes {
            let path = [above, &[label(node)]].concat();
            found.push((path.clone(), node));
            add(&path, &node.next_bids, found);
        }
    }

    let mut found = Vec::new();
    for root in &system.roots {
        add(&[], &root.bids, &mut found);
    }
    found
}

fn check(expected: &[&str], rules: impl IntoIterator<Item = SystemRule>) {
    let system = build(rules);
    let lines = all(&system).into_iter().map(|(path, node)| {
        let indent = "  ".repeat(path.len() - 1);
        format!("{indent}{} p:{}", label(node), node.priority)
    });
    assert_eq!(expected, lines.collect::<Vec<_>>());
}

fn openings(rules: impl IntoIterator<Item = SystemRule>) -> String {
    let system = build(rules);
    system.roots[0]
        .bids
        .iter()
        .map(|node| write(node.bid()))
        .collect::<Vec<_>>()
        .join(" ")
}

fn ranges(node: &BidNode) -> String {
    let range = |name: &str, range: Option<NumberRange>| range.map(|range| format!("{name} {range}"));
    let stops = |name: &str, stops: &Option<Stops>| stops.as_ref().map(|stops| format!("stops {name} {stops}"));
    let parts = [
        range("PC", node.points_range),
        range("S", node.spades_card_range),
        range("H", node.hearts_card_range),
        range("D", node.diamonds_card_range),
        range("C", node.clubs_card_range),
        stops("S", &node.spades_stops),
        stops("H", &node.hearts_stops),
        stops("D", &node.diamonds_stops),
        stops("C", &node.clubs_stops),
    ];
    parts.into_iter().flatten().collect::<Vec<_>>().join(" ")
}

fn flags(node: &BidNode) -> String {
    let settles = node.output_game_color.map(|color| format!("settles:{}", color.name()));
    let flags = [
        (node.opener_bid, "opener"),
        (node.one_round_forcing, "forcing"),
        (node.game_forcing, "game-forcing"),
        (node.sign_off, "sign-off"),
        (settles.is_some(), settles.as_deref().unwrap_or_default()),
    ];
    flags
        .iter()
        .filter(|(set, _)| *set)
        .map(|(_, name)| *name)
        .collect::<Vec<_>>()
        .join(" ")
}

#[test]
fn rules_of_the_seed_give_the_recorded_tree() {
    let rules = read(&seed_json("Naturalny")).unwrap().generator.unwrap();
    let system = generate("Naturalny", rules);
    let lines: Vec<_> = all(&system)
        .into_iter()
        .map(|(path, node)| {
            let (path, condition) = (path.join(" > "), node.condition.as_deref().unwrap_or_default());
            format!(
                "{path} | {} | p:{} | {} | {} | {condition}",
                node.node_id,
                node.priority,
                ranges(node),
                flags(node)
            )
        })
        .collect();
    assert_eq!(snapshot("Naturalny generated").lines().collect::<Vec<_>>(), lines);
}

#[test]
fn identity_of_a_bid_follows_from_its_rule_and_place() {
    let system = build([
        opening(4, suit(SuitSet::Clubs)),
        rule(5, RuleSection::Response, suit(SuitSet::Diamonds)),
    ]);
    let ids: Vec<_> = all(&system).iter().map(|(_, node)| node.node_id.to_string()).collect();
    assert_eq!((2, "347877f0-e5ac-3836-50d1-23d4b9510d33"), (ids.len(), ids[0].as_str()));
    assert_ne!(ids[0], ids[1]);
}

#[test]
fn patterns_open_what_they_name() {
    let cases = [
        (suit(SuitSet::Any), "1C 1D 1H 1S"),
        (suit(SuitSet::Majors), "1H 1S"),
        (suit(SuitSet::Minors), "1C 1D"),
        (suit(SuitSet::Diamonds), "1D"),
        (on_level(2, suit(SuitSet::Majors)), ""),
        (jump(suit(SuitSet::Majors)), "2H 2S"),
        (jump(on_level(3, suit(SuitSet::Majors))), "3H 3S"),
        (jump(on_level(1, suit(SuitSet::Majors))), ""),
        (kind(RuleBidKind::NoTrump), "1NT"),
        (on_level(3, kind(RuleBidKind::NoTrump)), "3NT"),
        (kind(RuleBidKind::Raise), ""),
        (kind(RuleBidKind::Double), ""),
        (kind(RuleBidKind::Redouble), ""),
    ];
    for (pattern, expected) in cases {
        assert_eq!(expected, openings([opening(1, pattern.clone())]), "{pattern:?}");
    }
}

#[test]
fn responses_stay_out_of_partners_suit_and_raise_it_to_game() {
    let raise = || kind(RuleBidKind::Raise);
    check(
        &["1H p:0", "  1S p:0", "  2C p:0", "  2D p:0", "  4H p:0"],
        [
            opening(1, suit(SuitSet::Hearts)),
            rule(2, RuleSection::Response, suit(SuitSet::Any)),
            rule(3, RuleSection::Response, raise()),
        ],
    );
    check(
        &["1D p:0", "  2D p:0", "  5D p:0"],
        [
            opening(1, suit(SuitSet::Diamonds)),
            rule(2, RuleSection::Response, raise()),
            rule(3, RuleSection::Response, on_level(2, raise())),
        ],
    );
}

#[test]
fn response_can_be_limited_to_one_kind_of_opening() {
    check(
        &["1H p:0", "  2H p:0", "1S p:0", "1NT p:0", "  2C p:0"],
        [
            opening(1, suit(SuitSet::Majors)),
            opening(2, kind(RuleBidKind::NoTrump)),
            SystemRule {
                after: Some(on_level(1, suit(SuitSet::Hearts))),
                ..rule(3, RuleSection::Response, on_level(2, kind(RuleBidKind::Raise)))
            },
            SystemRule {
                after: Some(on_level(1, kind(RuleBidKind::NoTrump))),
                ..rule(4, RuleSection::Response, suit(SuitSet::Clubs))
            },
        ],
    );
}

#[test]
fn defence_answers_the_openings_it_names_and_alike_ones_are_merged() {
    // The overcalls differ by what they promise in the opponents' suit, so only the double after both majors is one bid.
    check(
        &["(1H/1S) X p:0", "(1C) 1S p:10", "(1D) 1S p:10"],
        [
            SystemRule {
                after: Some(on_level(1, suit(SuitSet::Majors))),
                ..rule(1, RuleSection::Defence, kind(RuleBidKind::Double))
            },
            SystemRule {
                after: Some(on_level(1, suit(SuitSet::Minors))),
                opponent_suit_range: Some(range("0-3")),
                priority: 1,
                ..rule(2, RuleSection::Defence, suit(SuitSet::Spades))
            },
        ],
    );
}

#[test]
fn response_to_a_defence_is_not_a_response_to_an_opening() {
    check(
        &["1S p:0", "(1C/1D/1H) 1S p:0", "  2S p:0"],
        [
            opening(1, suit(SuitSet::Spades)),
            SystemRule {
                after: Some(on_level(1, suit(SuitSet::Any))),
                ..rule(2, RuleSection::Defence, suit(SuitSet::Spades))
            },
            SystemRule {
                after_defence: true,
                ..rule(3, RuleSection::Response, on_level(2, kind(RuleBidKind::Raise)))
            },
        ],
    );
}

/// The rule for 2♣ names no interjection, so it holds after any that leaves 2♣ as the lowest bid in the suit.
#[test]
fn response_after_an_interjection_comes_before_the_plain_one_and_climbs_over_it() {
    check(
        &["1H p:0", "  (X) XX p:0", "  (1S/1NT/X) 2C p:0", "  1NT p:0"],
        [
            opening(1, suit(SuitSet::Hearts)),
            rule(2, RuleSection::InterjectedResponse, on_level(2, suit(SuitSet::Clubs))),
            SystemRule {
                interjection: Some(kind(RuleBidKind::Double)),
                ..rule(3, RuleSection::InterjectedResponse, kind(RuleBidKind::Redouble))
            },
            rule(4, RuleSection::Response, kind(RuleBidKind::NoTrump)),
        ],
    );
}

#[test]
fn ranges_go_to_the_suits_they_are_about() {
    let system = build([
        SystemRule {
            after: Some(on_level(1, suit(SuitSet::Hearts))),
            bid_suit_range: Some(range("5+")),
            opponent_suit_range: Some(range("-2")),
            other_suits_range: Some(range("1-4")),
            opponent_stops: stops("1"),
            ..rule(1, RuleSection::Defence, suit(SuitSet::Spades))
        },
        SystemRule {
            after_defence: true,
            partner_suit_range: Some(range("0-2")),
            other_suits_range: Some(NumberRange::default()),
            ..rule(2, RuleSection::Response, suit(SuitSet::Diamonds))
        },
    ]);
    let written: Vec<_> = all(&system).into_iter().map(|(_, node)| ranges(node)).collect();
    assert_eq!(vec!["S 5+ H <2 D 1-4 C 1-4 stops H 1", "S 0-2"], written);
}

#[test]
fn empty_range_for_the_bid_suit_still_keeps_the_general_one_away_from_it() {
    let system = build([SystemRule {
        bid_suit_range: Some(NumberRange::default()),
        other_suits_range: Some(range("0-4")),
        ..opening(1, suit(SuitSet::Spades))
    }]);
    assert_eq!("H 0-4 D 0-4 C 0-4", ranges(&system.roots[0].bids[0]));
}

#[test]
fn rule_flags_and_roles_are_carried_over() {
    let system = build([
        SystemRule {
            one_round_forcing: true,
            settles_color: true,
            ..opening(1, suit(SuitSet::Spades))
        },
        SystemRule {
            interjection: Some(on_level(2, suit(SuitSet::Clubs))),
            game_forcing: true,
            sign_off: true,
            settles_color: true,
            ..rule(2, RuleSection::InterjectedResponse, kind(RuleBidKind::Double))
        },
    ]);
    let written: Vec<_> = all(&system).into_iter().map(|(_, node)| flags(node)).collect();
    assert_eq!(vec!["opener forcing settles:Spades", "game-forcing sign-off"], written);
}

#[test]
fn lower_priority_number_wins_and_higher_suits_can_come_first() {
    let majors = SystemRule {
        priority: 2,
        higher_first: true,
        ..opening(1, suit(SuitSet::Majors))
    };
    check(&["1H p:21", "1S p:20"], [majors]);
}

#[test]
fn condition_is_put_together_from_the_rule() {
    let spades = || opening(1, suit(SuitSet::Spades));
    let with = |points: &str, own: &str, other: &str| {
        let range = |text: &str| (!text.is_empty()).then(|| range(text));
        SystemRule {
            points_range: range(points),
            bid_suit_range: range(own),
            other_suits_range: range(other),
            ..spades()
        }
    };
    let forcing = |game, sign_off| SystemRule {
        one_round_forcing: true,
        game_forcing: game,
        sign_off,
        ..spades()
    };
    let told = SystemRule {
        condition: Some("długi kolor {kolor}".to_string()),
        ..with("12+", "", "")
    };
    let no_suit = SystemRule {
        condition: Some("Kolor: {kolor} .".to_string()),
        ..opening(1, kind(RuleBidKind::NoTrump))
    };

    let cases = [
        (spades(), ""),
        (with("12-14", "", ""), "12-14 PC."),
        (with("15+", "5+", ""), "15+ PC, 5+ pików."),
        (
            with("15-15", "6-6", "-3"),
            "Dokładnie 15 PC, dokładnie 6 pików, 0-3 kierów, 0-3 kar, 0-3 trefli.",
        ),
        (with("", "-4", "0-4"), "Brak piątki."),
        (with("", "1-4", "0-4"), "1-4 pików, 0-4 kierów, 0-4 kar, 0-4 trefli."),
        (forcing(false, false), "Forsujące."),
        (forcing(true, true), "Forsujące do końcówki, do gry."),
        (told, "długi kolor pików"),
        (no_suit, "Kolor:  ."),
    ];
    for (rule, expected) in cases {
        assert_eq!(Some(expected), build([rule]).roots[0].bids[0].condition.as_deref());
    }
}

#[test]
fn condition_names_the_stop_in_the_opponents_suit() {
    let cases = [
        (SuitSet::Clubs, "0", "Bez zatrzymania w treflach."),
        (SuitSet::Diamonds, "1", "Zatrzymanie w karach."),
        (SuitSet::Hearts, "1", "Zatrzymanie w kierach."),
        (SuitSet::Spades, "2", "Zatrzymanie w pikach."),
    ];
    for (opponents, count, expected) in cases {
        let system = build([SystemRule {
            after: Some(on_level(1, suit(opponents))),
            opponent_stops: stops(count),
            ..rule(1, RuleSection::Defence, kind(RuleBidKind::NoTrump))
        }]);
        assert_eq!(Some(expected), system.roots[1].bids[0].condition.as_deref());
    }
}

// --- Generating again. The starting tree is 1♥ and 1♠, each with a raise to the two level. ---

fn majors(points: i32) -> SystemRule {
    SystemRule {
        points_range: Some(NumberRange::new(points, None)),
        ..opening(1, suit(SuitSet::Majors))
    }
}

fn raise(points: i32) -> SystemRule {
    SystemRule {
        points_range: Some(NumberRange::new(points, None)),
        ..rule(2, RuleSection::Response, on_level(2, kind(RuleBidKind::Raise)))
    }
}

fn say(node: &BidNode) -> String {
    format!("{} {}", write(node.bid()), node.points_range.unwrap_or_default())
}

/// Checks the openings after a change by hand, `>` before a response and `>>` before what follows it, and the conflicts.
fn check_again(change: impl Fn(&mut Vec<BidNode>), rules: impl IntoIterator<Item = SystemRule>, expected: &str, conflicts: &str) {
    let mut current = build([majors(12), raise(6)]);
    change(&mut current.roots[0].bids);
    let (result, found) = regenerate(&current, rules.into_iter().collect());

    let openings = result.roots[0].bids.iter().map(|opening| {
        let responses = opening.next_bids.iter().map(|response| {
            let rebids = response.next_bids.iter().map(|rebid| format!(" >> {}", say(rebid)));
            format!(" > {}{}", say(response), rebids.collect::<String>())
        });
        say(opening) + &responses.collect::<String>()
    });
    assert_eq!(expected, openings.collect::<Vec<_>>().join(" ; "));

    let paths: Vec<_> = found
        .into_iter()
        .map(|conflict| conflict.path.replace('♡', "H").replace('♠', "S"))
        .collect();
    assert_eq!(conflicts, paths.join(" ; "));
}

fn written(node: TestNode) -> BidNode {
    (*node).clone()
}

fn points(node: &mut BidNode, lower: i32) {
    node.points_range = Some(NumberRange::new(lower, None));
}

#[test]
fn same_rules_leave_the_seed_with_its_hand_made_changes() {
    let json = seed_json("Naturalny");
    let system = read(&json).unwrap();
    let (result, conflicts) = regenerate(&system, system.generator.clone().unwrap());

    // The stored document has 1.0 in places where the rules write 1.
    let whole = |json: &str| json.replace("Stops\": 1.0", "Stops\": 1");
    assert!(whole(&json) == whole(&dump(&result, true)));
    assert_eq!(Vec::<Conflict>::new(), conflicts);
}

#[test]
fn hand_made_changes_stay_where_the_rules_did_not_touch_them() {
    let hearts = |bids: &mut Vec<BidNode>| points(&mut bids[0], 11);
    let both = |bids: &mut Vec<BidNode>| {
        points(&mut bids[0], 11);
        points(&mut bids[1].next_bids[0], 5);
    };

    check_again(|_| {}, [majors(13), raise(7)], "1H 13+ > 2H 7+ ; 1S 13+ > 2S 7+", "");
    check_again(both, [majors(12), raise(6)], "1H 11+ > 2H 6+ ; 1S 12+ > 2S 5+", "");
    check_again(hearts, [majors(12), raise(7)], "1H 11+ > 2H 7+ ; 1S 12+ > 2S 7+", "");
    check_again(both, [majors(13), raise(7)], "1H 13+ > 2H 7+ ; 1S 13+ > 2S 7+", "1H ; 1S 2S");
}

#[test]
fn deleted_bid_stays_deleted_until_the_rules_change_it() {
    let delete = |bids: &mut Vec<BidNode>| bids[0].next_bids.clear();
    check_again(delete, [majors(12), raise(6)], "1H 12+ ; 1S 12+ > 2S 6+", "");
    check_again(delete, [majors(12), raise(7)], "1H 12+ > 2H 7+ ; 1S 12+ > 2S 7+", "1H 2H");
}

#[test]
fn bid_whose_rule_is_gone_goes_too_and_is_reported_only_when_it_was_changed() {
    let describe = |bids: &mut Vec<BidNode>| bids[0].next_bids[0].description = Some("mine".to_string());
    check_again(describe, [majors(12)], "1H 12+ ; 1S 12+", "1H 2H");
}

#[test]
fn added_bids_stay_with_everything_under_them_while_their_parent_does() {
    let add = |bids: &mut Vec<BidNode>| {
        bids[0]
            .next_bids
            .insert(0, written(node("1NT").pts("8+").next([node("3NT").pts("18+")])));
        bids.insert(0, written(node("1C").pts("16+")));
    };
    let expected = "1H 13+ > 2H 7+ > 1NT 8+ >> 3NT 18+ ; 1S 13+ > 2S 7+ ; 1C 16+";
    check_again(add, [majors(13), raise(7)], expected, "");

    let below = |bids: &mut Vec<BidNode>| bids[0].next_bids[0].next_bids.push(written(node("4H").pts("15+")));
    check_again(below, [majors(12)], "1H 12+ ; 1S 12+", "1H 2H 4H");
}

#[test]
fn marks_of_the_engine_are_no_change() {
    let mark = |bids: &mut Vec<BidNode>| {
        bids[0].is_from_system = true;
        bids[0].explanation = Some("said".to_string());
        bids[0].ai_source = Some("somewhere".to_string());
    };
    check_again(mark, [majors(13), raise(6)], "1H 13+ > 2H 6+ ; 1S 13+ > 2S 6+", "");
}

#[test]
fn path_of_a_conflict_shows_the_interjections() {
    let over_spades = SystemRule {
        interjection: Some(suit(SuitSet::Spades)),
        ..rule(3, RuleSection::InterjectedResponse, on_level(3, kind(RuleBidKind::Raise)))
    };
    let mut current = build([majors(12), over_spades]);
    current.roots[0].bids[0].next_bids[0].description = Some("mine".to_string());

    let (_, conflicts) = regenerate(&current, vec![majors(12)]);
    assert_eq!(
        vec!["1♡ (1♠/2♠) 3♡"],
        conflicts.iter().map(|conflict| conflict.path.as_str()).collect::<Vec<_>>()
    );
}

#[test]
fn other_roots_are_passed_on_and_the_new_rules_are_stored() {
    let mut current = build([majors(12), raise(6)]);
    current.roots.push(Root {
        name: Some("Konwencje".to_string()),
        bids: vec![written(node("4NT"))],
    });
    let (result, _) = regenerate(&current, vec![majors(12)]);
    let names: Vec<_> = result.roots.iter().filter_map(|root| root.name.as_deref()).collect();
    assert_eq!(
        (vec!["Otwarcia", "Obrona", "Konwencje"], Some(1)),
        (names, result.generator.map(|rules| rules.len()))
    );
}

#[test]
fn tree_written_by_hand_is_kept_beside_the_generated_one() {
    let current = document(vec![(OPENINGS, vec![testing::node("1H").pts("11+").h("5+")]), (DEFENCES, vec![])]);
    let (result, conflicts) = regenerate(&current, vec![majors(12)]);
    assert_eq!(
        vec!["1H 12+", "1S 12+", "1H 11+"],
        result.roots[0].bids.iter().map(say).collect::<Vec<_>>()
    );
    assert_eq!(0, conflicts.len());
}
