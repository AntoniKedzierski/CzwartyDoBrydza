//! Scenarios of the engine, the recorded auctions and the recorded practice deals.

use std::sync::Arc;

use super::bot_auction;
use super::*;
use crate::bidding::call::{BidColor, DENOMINATIONS};
use crate::dealing::convention;
use crate::dealing::generator::{Deal, generate};
use crate::dealing::random::DealRandom;
use crate::dealing::request::{PracticeRequest, PracticeRole};
use crate::error::ErrorKind;
use crate::system::json::{BidNode, DEFENCES, OPENINGS};
use crate::testing::*;

const BALANCED_13: &str = "KQ5.A742.K83.J64";
const SPADES_13: &str = "AK742.83.K94.Q64";
const WEAK_3: &str = "974.Q83.J9432.64";
const HEARTS_14: &str = "K83.AQJ52.K83.64";
const HEARTS_16: &str = "K83.AQJ52.KQ3.64";

struct Answer {
    call: String,
    from_system: bool,
    explanation: String,
    branches: Vec<Branch>,
}

/// North deals. The engine has to make the calls the scenario says its seat made, and the stateless one has to agree with it.
fn try_ask(system: System, cards: &str, text: &str) -> Result<Answer, String> {
    let hand = hand(cards);
    let history = calls(text);
    let seat = Seat::North.plus(history.len());
    let mut engine = SeatEngine::new(&system, hand, seat);
    let mut auction = Auction::new(Seat::North);

    for &made in &history {
        if auction.turn() == seat {
            assert_eq!(made, engine.choose(&auction).unwrap().bid, "{text}");
        }
        auction.submit(made).unwrap();
    }

    let answer = engine.choose(&auction);
    let branches = engine.branches().to_vec();
    let stateless = Engine::new(Arc::new(system)).next_call(hand, Seat::North, &history);
    match (&answer, &stateless) {
        (Ok(choice), Ok(decision)) => {
            assert_eq!((choice.bid, choice.node.is_some()), (decision.call, decision.node_id.is_some()));
            assert_eq!(choice.explanation, decision.explanation);
        }
        (Err(message), Err(error)) => assert_eq!((ErrorKind::BiddingFailed, message), (error.kind, &error.message)),
        _ => panic!("{answer:?} and {stateless:?}"),
    }

    answer.map(|choice| Answer {
        call: write(choice.bid),
        from_system: choice.node.is_some(),
        explanation: choice.explanation.unwrap_or_default(),
        branches,
    })
}

fn ask(system: System, cards: &str, text: &str) -> Answer {
    try_ask(system, cards, text).unwrap()
}

fn open<const N: usize>(openings: [TestNode; N]) -> String {
    ask(build(openings, []), BALANCED_13, "").call
}

fn natural(answer: &Answer) -> &str {
    assert!(!answer.from_system);
    &answer.call
}

fn settles(color: BidColor) -> impl FnOnce(&mut BidNode) {
    move |node| node.output_game_color = Some(color)
}

// --- Recorded auctions ---

fn line(system: &System, deal: &Deal, index: usize) -> String {
    let result = bot_auction::run(system, deal);
    let calls: Vec<_> = result
        .choices
        .iter()
        .map(|choice| match choice.node {
            Some(node) => format!("{}:{}", write(choice.bid), &system.node(node).written.node_id.to_string()[..8]),
            None => write(choice.bid),
        })
        .collect();

    let end = match (&result.error, result.contract) {
        (Some(error), _) => format!("! {}", error.split(':').next().unwrap()),
        (None, None) => "passed out".to_string(),
        (None, Some(contract)) => {
            let doubling = ["", " X", " XX"][contract.doubling as usize];
            format!(
                "{} {}{doubling}",
                &contract.declarer.name()[..1],
                write(Bid::submit(contract.level, contract.color))
            )
        }
    };
    format!("{index}|{}|{}|{end}", &deal.dealer.name()[..1], calls.join(" "))
}

#[test]
fn bots_bid_the_recorded_auctions() {
    for name in SEEDS {
        let system = seed(name);
        let deals = generate(500, Some("snapshot"));
        let recorded = snapshot(name);

        assert_eq!(500, recorded.lines().count());
        for (index, expected) in recorded.lines().enumerate() {
            let hands = deals[index].hands.map(write_hand).join("  ");
            assert_eq!(expected, line(&system, &deals[index], index), "{name}: {hands}");
        }
    }
}

#[test]
fn every_call_of_an_auction_is_found_again_from_the_auction_alone() {
    for name in SEEDS {
        let system = Arc::new(seed(name));
        let engine = Engine::new(system.clone());

        for deal in generate(500, Some("snapshot")) {
            let result = engine.bid_out(&deal);
            let calls: Vec<_> = result.calls.iter().map(|decision| decision.call).collect();
            for (index, expected) in result.calls.iter().enumerate() {
                let hand = deal.hand(deal.dealer.plus(index));
                assert_eq!(expected, &engine.next_call(hand, deal.dealer, &calls[..index]).unwrap());
            }
            if let Some(error) = result.error {
                let hand = deal.hand(deal.dealer.plus(calls.len()));
                assert_eq!(error, engine.next_call(hand, deal.dealer, &calls).unwrap_err().message);
            }
        }
    }
}

// --- Calls found in the tree ---

#[test]
fn the_best_matching_opening_is_chosen() {
    let preferred = |node: &mut BidNode| node.is_preferred = true;
    let later = |node: &mut BidNode| node.priority = 1;

    assert_eq!(
        "1H",
        open([node("1NT").pts("12-14"), node("1H").pts("12+").h("4+"), node("1C").pts("20+")])
    );
    assert_eq!("1NT", open([node("1NT").pts("12-14"), node("1H").pts("12+").with(later)]));
    assert_eq!("1NT", open([node("1NT").with(preferred), node("1H")]));
    assert_eq!("1H", open([node("1NT").with(preferred).with(later), node("1H")]));
    assert_eq!("1NT", open([node("1NT"), node("1H").with(|node| node.is_disabled = true)]));
}

#[test]
fn passes_when_nothing_matches() {
    let answer = ask(build([node("1NT").pts("15-17")], []), BALANCED_13, "");
    assert_eq!("p", natural(&answer));
}

#[test]
fn system_bid_is_explained_by_its_condition() {
    let answer = ask(build([node("1NT").pts("12-14")], []), BALANCED_13, "p p p");
    assert_eq!(
        ("1NT", true, "1NT 12-14"),
        (answer.call.as_str(), answer.from_system, answer.explanation.as_str())
    );
}

#[test]
fn legal_opening_is_preferred_to_a_defence() {
    let system = build([node("1S").pts("12+").s("5+")], [node("X").pts("12+").after("1H")]);
    assert_eq!("1S", ask(system, SPADES_13, "1H").call);
}

#[test]
fn defence_answers_only_the_bids_it_lists() {
    for (opening, expected) in [("1H", "X"), ("1S", "X"), ("1D", "p")] {
        let system = build([], [node("X").pts("12+").after("1H 1S"), node("2C")]);
        assert_eq!(expected, ask(system, BALANCED_13, opening).call);
    }
}

#[test]
fn response_is_a_matching_child_of_partners_bid() {
    for (cards, expected) in [("KJ74.Q83.J942.64", "1S"), ("K74.Q83.J9432.64", "2H"), ("K74.KQ83.Q943.64", "3H")] {
        let responses = [
            node("2H").pts("6-9").h("3+"),
            node("1S").pts("6+").s("4+"),
            node("3H").pts("10-12").h("4+"),
        ];
        let system = build([node("1H").pts("12-17").h("5+").next(responses)], []);
        assert_eq!(expected, ask(system, cards, "1H p").call);
    }
}

#[test]
fn convention_beats_a_cheaper_response() {
    let jacoby = node("2NT").with(|node| node.convention = Some("Jacoby".to_string()));
    assert_eq!(
        "2NT",
        ask(build([node("1H").next([node("1S"), jacoby])], []), BALANCED_13, "1H p").call
    );
}

#[test]
fn opener_rebids_under_the_response() {
    let raise = node("2H").pts("6-9").next([node("3H").pts("15"), node("4H").pts("16-17")]);
    assert_eq!(
        "4H",
        ask(build([node("1H").pts("12-17").next([raise])], []), HEARTS_16, "1H p 2H p").call
    );
}

#[test]
fn interjection_switches_to_the_variant_written_for_it() {
    let system = || build([node("1H").next([node("2H").pts("6-9"), node("2H").pts("0-9").after("X")])], []);
    let hand = "K74.Q83.J9432.64";

    assert_eq!("2H 6-9", ask(system(), hand, "1H p").explanation);
    assert_eq!("2H 0-9", ask(system(), hand, "1H X").explanation);
    assert_eq!("2H 6-9", ask(system(), hand, "1H 1S").explanation);
    assert_eq!("p", ask(system(), WEAK_3, "1H p").call);
}

#[test]
fn partner_reads_the_variant_that_was_bid() {
    let system = || {
        build(
            [node("1H").next([node("2H").next([node("4H")]), node("2H").after("X").next([node("3H")])])],
            [],
        )
    };
    assert_eq!("4H", ask(system(), BALANCED_13, "1H p 2H p").call);
    assert_eq!("3H", ask(system(), BALANCED_13, "1H X 2H p").call);
}

#[test]
fn continuation_adds_the_children_of_the_other_node() {
    let target = node("1S").next([node("2S").s("4+")]);
    let id = target.node_id;
    let source = node("1S")
        .next([node("2C").c("6+")])
        .with(|node| node.continuation_node_id = Some(id));
    let openings = [
        node("1C").next([node("1H").next([source])]),
        node("1D").next([node("1H").next([target])]),
    ];
    assert_eq!("2S", ask(build(openings, []), "KJ74.KQ83.J942.6", "1C p 1H p 1S p").call);
}

#[test]
fn branch_under_a_disabled_bid_is_unreachable() {
    let hidden = || node("2H").with(|node| node.is_disabled = true).next([node("4H")]);
    let system = || build([node("1H").pts("12+").next([hidden()])], []);
    assert!(!ask(system(), WEAK_3, "1H p").from_system);
    assert!(!ask(system(), BALANCED_13, "1H p 2H p").from_system);
}

#[test]
fn two_meanings_of_partners_bid_have_to_agree_on_the_answer() {
    let meanings =
        |weak: [TestNode; 1], strong: Vec<TestNode>| build([node("1C").pts("12-14").next(weak), node("1C").pts("18+").next(strong)], []);

    let agreed = ask(meanings([node("1D").pts("0-7")], vec![node("1D").pts("0-7")]), WEAK_3, "1C p");
    assert_eq!(("1D", 2), (agreed.call.as_str(), agreed.branches.len()));

    let error = |system| try_ask(system, BALANCED_13, "1C p").err().unwrap();
    assert_eq!(
        "Multiple tree branches possible: 1♢: 1D \n\r1♡: 1H ",
        error(meanings([node("1D")], vec![node("1H")]))
    );
    assert!(error(meanings([node("2NT")], vec![])).starts_with("Some branches are system, some are natural: 2NT·("));
}

// --- Natural calls ---

#[test]
fn bids_game_in_the_settled_suit_when_strong_enough() {
    for (cards, expected) in [(HEARTS_16, "4H"), ("K83.AQ752.K83.64", "4H"), ("K83.AQ752.Q83.64", "p")] {
        let raise = node("3H").pts("10-12").h("4+").with(settles(BidColor::Hearts));
        let system = build([node("1H").pts("12-17").h("5+").next([raise])], []);
        assert_eq!(expected, natural(&ask(system, cards, "1H p 3H p")));
    }
}

#[test]
fn game_forcing_keeps_the_auction_open_with_the_best_fit() {
    let forcing = node("2C").pts("12+").c("4+").with(|node| node.game_forcing = true);
    let system = build([node("1H").pts("12-17").h("5+").next([forcing])], []);
    assert_eq!("3C", natural(&ask(system, HEARTS_14, "1H p 2C p")));
}

#[test]
fn one_round_force_is_answered_with_the_longest_suit() {
    for (calls, expected) in [("1H p 1S p", "2H"), ("1H p 1S 2D", "p")] {
        let forcing = node("1S").pts("6+").s("4+").with(|node| node.one_round_forcing = true);
        let system = build([node("1H").pts("12-17").h("5+").next([forcing])], []);
        assert_eq!(expected, natural(&ask(system, HEARTS_14, calls)));
    }
}

#[test]
fn natural_bids_after_one_response() {
    let balanced = |call| node(call).pts("13-15").s("3+").h("2+").d("3+").c("3+");
    let cases = [
        (node("1S").pts("8-10").s("4+"), HEARTS_16, "1H p 1S p", "2S"),
        (node("1S").pts("8-10").s("4+"), HEARTS_14, "1H p 1S p", "p"),
        (balanced("2NT"), HEARTS_14, "1H p 2NT p", "3NT"),
        (balanced("3NT"), HEARTS_14, "1H p 3NT p", "p"),
        (node("3H").pts("10-12").h("4+"), HEARTS_16, "1H p 3H 4S", "X"),
    ];
    for (response, cards, calls, expected) in cases {
        let system = build([node("1H").pts("12-17").h("5+").next([response])], []);
        assert_eq!(expected, natural(&ask(system, cards, calls)), "{calls}");
    }
}

#[test]
fn moves_out_of_three_no_trump_into_a_nine_card_fit() {
    let system = build([node("1S").pts("12-17").s("5+").next([node("3NT").pts("13-15").s("4+")])], []);
    assert_eq!("4S", natural(&ask(system, "AQJ52.K83.K83.64", "1S p 3NT p")));
}

#[test]
fn supports_partner_at_the_two_level_when_the_system_bid_was_taken_away() {
    for (cards, expected) in [("KQ5.73.Q942.K642", "2C"), ("QJ5.73.J942.9642", "p")] {
        let system = || build([node("1C").pts("12+").c("4+").next([node("1D").d("4+")])], []);
        assert_eq!("1D", ask(system(), cards, "1C p").call);
        assert_eq!(expected, natural(&ask(system(), cards, "1C 1H")));
    }
}

#[test]
fn natural_bid_that_means_something_in_the_system_becomes_a_pass() {
    let response = node("1S")
        .pts("6+")
        .s("4+")
        .with(|node| node.one_round_forcing = true)
        .next([node("2H").pts("16-17")]);
    let answer = ask(
        build([node("1H").pts("12-17").h("5+").next([response])], []),
        HEARTS_14,
        "1H p 1S p",
    );
    assert_eq!("p", natural(&answer));
    assert!(answer.explanation.starts_with("Odzywka naturalna anulowana"));
}

// --- Quirks ---

#[test]
fn q03_a_minimum_hand_raises_the_settled_suit_instead_of_passing() {
    let raise = node("2S").pts("12-14").s("4+").with(settles(BidColor::Spades));
    let system = build(
        [node("1D").pts("12-17").d("4+").next([node("1S").pts("6-9").s("4+").next([raise])])],
        [],
    );
    assert_eq!("3S", ask(system, "KJ74.Q83.J942.64", "1D p 1S p 2S p").call);
}

#[test]
fn q04_no_trump_invitation_out_of_reach_ends_in_a_pass() {
    let response = node("3C").pts("10-11").s("3+").h("2+").d("2+").c("4+");
    let answer = ask(
        build([node("1D").pts("12-17").d("4+").next([response])], []),
        "KQ84.K83.AJ92.64",
        "1D p 3C p",
    );
    assert_eq!("p", answer.call);
    assert_eq!("Nie można zgłosić 3NoTrump, gdyż limit wynosił 2NoTrump.", answer.explanation);
}

#[test]
fn q06_after_partner_leaves_the_system_own_promises_are_counted_as_his() {
    for cards in ["AQ752.K83.Q83.64", "AQJ52.K83.K83.64"] {
        let system = build([node("1S").pts("12-17").s("5+").next([node("2S").pts("6-9")])], []);
        let answer = ask(system, cards, "1S p 3S p");
        assert_eq!("4S", natural(&answer));
        assert!(matches!(answer.branches[..], [Branch { off_system: Some(_), .. }]));
    }
}

#[test]
fn q07_off_system_branch_can_return_to_the_tree() {
    let system = || {
        build(
            [node("1S")
                .pts("12-17")
                .s("5+")
                .next([node("3C").pts("10+").next([node("3H").h("3+")])])],
            [],
        )
    };
    let cards = "AQJ52.K83.K83.64";

    let left = ask(system(), cards, "1S p 2D p");
    assert_eq!(("2S", Some(call("2S"))), (left.call.as_str(), left.branches[0].off_system));

    let returned = ask(system(), cards, "1S p 2D p 2S p 3C p");
    assert_eq!(
        ("3H", true, None),
        (returned.call.as_str(), returned.from_system, returned.branches[0].off_system)
    );
}

#[test]
fn q08_after_losing_the_thread_partners_next_bid_is_read_as_an_opening() {
    let two_hearts = node("2H").pts("6-10").h("6+").next([node("4H").pts("14+").h("3+")]);
    let answer = ask(
        build([node("1C").pts("12+").c("3+"), two_hearts], []),
        "K8.A742.KQ983.J6",
        "1C p p 1S 2H p",
    );
    assert_eq!(("4H", true), (answer.call.as_str(), answer.from_system));
}

#[test]
fn q10_no_trump_as_the_settled_color_fails() {
    let settled = node("2NT").pts("10+").with(settles(BidColor::NoTrump));
    let system = build([node("1NT").pts("12-14").next([settled])], []);
    assert_eq!("Invalid color", try_ask(system, BALANCED_13, "1NT p 2NT p").err().unwrap());
}

#[test]
fn q12_after_partners_pass_the_engine_always_passes() {
    let system = build([node("1S").pts("12+").s("5+").next([node("2S").pts("6-9")])], []);
    assert_eq!("Nie wiadomo co zrobić.", ask(system, "AKQJ52.AK3.AK8.6", "1S 2H p p").explanation);

    let system = build([node("1C").pts("12+"), node("1H").pts("6+")], []);
    let answer = ask(system, "K8.A742.KQ983.J6", "1C 1S p 2S X p p 3S p p");
    assert_eq!("Licytacja karna nie zaimplementowana.", answer.explanation);
}

#[test]
fn q15_open_upper_bound_is_enough_for_a_no_trump_game() {
    assert_eq!(
        "3NT",
        ask(build([node("1C").pts("12+").c("3+")], []), "8642.8642.8642.2", "1C p").call
    );
}

#[test]
fn q16_defence_sending_to_the_openings_ends_in_a_pass() {
    let redirect = node("X").after("1H").with(|node| node.go_to_openings = true);
    let defence = || node("2C").pts("12+").after("1H");
    let opening = || node("1NT").pts("15-17");

    assert_eq!("2C", ask(build([opening()], [defence()]), BALANCED_13, "1H").call);
    assert_eq!("p", ask(build([opening()], [redirect, defence()]), BALANCED_13, "1H").call);
}

#[test]
fn q17_defence_without_interjections_is_a_second_meaning_of_partners_opening() {
    let opening = || node("1H").pts("12-17").h("5+").next([node("2H")]);
    let cards = "K74.Q83.J9432.64";

    assert_eq!("2H", ask(build([opening()], []), cards, "1H p").call);
    let error = try_ask(build([opening()], [node("1H").next([node("X")])]), cards, "1H p")
        .err()
        .unwrap();
    assert!(error.starts_with("Multiple tree branches possible"));
}

#[test]
fn q18_two_meanings_continued_by_the_same_bids_are_an_error() {
    let shared = node("1C").next([node("1D")]);
    let id = shared.node_id;
    let meaning = |points: &str| node("1C").pts(points).with(|node| node.continuation_node_id = Some(id));
    let system = build_roots(vec![
        (OPENINGS, vec![meaning("12-14"), meaning("18+")]),
        (DEFENCES, vec![]),
        ("Konwencje", vec![shared]),
    ]);
    let error = try_ask(system, WEAK_3, "1C p").err().unwrap();
    assert_eq!("An item with the same key has already been added. Key: 1♢", error);
}

// --- The stateless engine ---

fn engine<const O: usize, const D: usize>(openings: [TestNode; O], defences: [TestNode; D]) -> Engine {
    Engine::new(Arc::new(build(openings, defences)))
}

fn next(engine: &Engine, cards: &str, text: &str) -> String {
    write(engine.next_call(hand(cards), Seat::North, &calls(text)).unwrap().call)
}

#[test]
fn hint_follows_what_the_player_chose() {
    let engine = engine(
        [
            node("1H")
                .pts("12-17")
                .h("5+")
                .next([node("2H").pts("6-9").next([node("4H").pts("13+")])]),
            node("1NT")
                .pts("12-14")
                .with(|node| node.priority = -1)
                .next([node("2H").next([node("2S")])]),
        ],
        [],
    );
    assert_eq!("1NT", next(&engine, HEARTS_14, ""));
    assert_eq!("4H", next(&engine, HEARTS_14, "1H p 2H p"));
    assert_eq!("2S", next(&engine, HEARTS_14, "1NT p 2H p"));
}

#[test]
fn player_who_passed_an_opening_may_still_come_in() {
    let engine = engine([node("1C").pts("12-14")], [node("X").pts("12+").after("1H")]);
    assert_eq!("1C", next(&engine, BALANCED_13, ""));
    assert_eq!("X", next(&engine, BALANCED_13, "p 1H p p"));
}

#[test]
fn player_who_passed_partners_opening_still_knows_what_it_was() {
    let responses = [node("2H").pts("6-9"), node("2S").next([node("4S")])];
    let engine = engine(
        [node("1H").pts("12-17").next(responses), node("2S").pts("6-10").next([node("3S")])],
        [],
    );
    let cards = "K74.Q83.J9432.64";
    assert_eq!("2H", next(&engine, cards, "1H p"));
    assert_ne!("3S", next(&engine, cards, "1H p p 2C 2S p"));
}

#[test]
fn own_bid_after_partners_pass_is_not_looked_up_among_his_answers() {
    let engine = engine([node("1H").next([node("2S").next([node("3C").next([node("3H")])])])], []);
    let hint = engine
        .next_call(hand("K8374.AQJ52.K8.4"), Seat::North, &calls("1H 2D p p 2S p 3C p"))
        .unwrap();
    assert_eq!(None, hint.node_id);
}

#[test]
fn failure_at_an_earlier_turn_does_not_stop_the_hints() {
    let spade = node("1S").next([node("1NT").next([node("3NT")])]);
    let engine = engine(
        [
            node("1C").pts("12-14").next([node("1D")]),
            node("1C").pts("18+").next([node("1H"), spade]),
        ],
        [],
    );

    let error = engine.next_call(hand(HEARTS_14), Seat::North, &calls("1C p")).unwrap_err();
    assert_eq!(ErrorKind::BiddingFailed, error.kind);
    assert_eq!("3NT", next(&engine, HEARTS_14, "1C p 1S p 1NT p"));
}

#[test]
fn explains_the_last_call() {
    let raise = node("2H").pts("6-9").with(|node| node.convention = Some("Raise".to_string()));
    let engine = engine([node("1H").pts("12-17").next([raise])], []);
    let explain = |text| {
        engine
            .explain(Seat::North, &calls(text))
            .map(|meaning| (meaning.from_system, meaning.explanation))
    };

    assert_eq!(Ok((true, "1H 12-17".to_string())), explain("1H"));
    assert_eq!(Ok((true, "2H 6-9 ⟨Raise⟩".to_string())), explain("1H p 2H"));
    assert_eq!(Ok((false, "Pas.".to_string())), explain("1H p"));
    assert!(!explain("1H p 3H").unwrap().0);
    assert_eq!(ErrorKind::InvalidAuction, explain("").unwrap_err().kind);
}

#[test]
fn warns_about_a_bid_the_hand_cannot_make() {
    let disabled = node("1NT").pts("12-14").with(|node| node.is_disabled = true);
    let engine = engine([node("1H").pts("12-17").h("5+"), node("1NT").pts("15-17"), disabled], []);
    let check = |text| engine.check(hand(HEARTS_14), Seat::North, &calls(text)).unwrap();
    let suggested = |warning: &replay::CallWarning| write(warning.suggested.as_ref().unwrap().call);

    assert_eq!(None, check("1H"));
    assert_eq!(None, check("p"));

    let promised = check("1NT").unwrap();
    assert_eq!(
        (Some("1NT 15-17"), "1H"),
        (promised.promised.as_deref(), suggested(&promised).as_str())
    );

    let unknown = check("3C").unwrap();
    assert_eq!((None, "1H"), (unknown.promised.as_deref(), suggested(&unknown).as_str()));
}

#[test]
fn natural_bid_the_engine_would_make_is_no_reason_for_a_warning() {
    let response = node("1S").pts("8-10").s("4+");
    let engine = engine([node("1H").pts("12-17").h("5+").next([response])], []);
    let check = |text| engine.check(hand(HEARTS_16), Seat::North, &calls(text)).unwrap();
    assert_eq!(None, check("1H p 1S p 2S"));
    assert!(check("1H p 1S p 3S").is_some());
}

/// One seat says anything the rules allow, the others bid with the engine. It may lose its way, but only in the agreed manner.
#[test]
fn hints_survive_a_player_who_bids_at_random() {
    for name in SEEDS {
        let engine = Engine::new(Arc::new(seed(name)));
        let mut hints = 0;

        for (index, deal) in generate(300, Some("random player")).iter().enumerate() {
            let mut random = DealRandom::for_deal(Some("random calls"), index as i32);
            let mut auction = Auction::new(deal.dealer);

            while !auction.is_completed() && auction.calls().len() < bot_auction::MAX_CALLS {
                let seat = auction.turn();
                let mut call = match engine.next_call(deal.hand(seat), deal.dealer, auction.calls()) {
                    Ok(decision) => decision.call,
                    Err(error) => {
                        assert_eq!(ErrorKind::BiddingFailed, error.kind);
                        Bid::PASS
                    }
                };
                if seat == Seat::South {
                    hints += 1;
                    let levels = DENOMINATIONS.map(|color| Bid::submit(auction.lowest_level(color), color));
                    let legal: Vec<_> = levels.into_iter().filter(|bid| bid.level <= Some(7)).collect();
                    if !legal.is_empty() && random.next(3) > 0 {
                        call = legal[random.next(legal.len())];
                    }
                }

                auction.submit(call).unwrap();
                engine.explain(deal.dealer, auction.calls()).unwrap();
                engine.check(deal.hand(seat), deal.dealer, auction.calls()).unwrap();
            }
        }
        assert!(hints > 300);
    }
}

#[test]
fn system_shared_by_many_tables_bids_the_same_and_stays_as_loaded() {
    for name in SEEDS {
        let system = Arc::new(seed(name));
        let engine = Engine::new(system.clone());
        assert!(Arc::ptr_eq(&system, engine.system()));

        let deals = generate(300, Some("shared"));
        let bid_all = |engine: &Engine| deals.iter().map(|deal| engine.bid_out(deal)).collect::<Vec<_>>();
        let expected = bid_all(&Engine::new(Arc::new(seed(name))));
        std::thread::scope(|scope| {
            let tables: Vec<_> = (0..8).map(|_| scope.spawn(|| bid_all(&engine))).collect();
            for table in tables {
                assert_eq!(expected, table.join().unwrap());
            }
        });
        assert!(seed_json(name) == system.dump(true), "{name}");
    }
}

#[test]
fn refuses_a_finished_auction() {
    let error = engine([node("1H")], [])
        .next_call(hand(HEARTS_14), Seat::North, &calls("p p p p"))
        .unwrap_err();
    assert_eq!(
        (ErrorKind::InvalidAuction, "The auction is already over."),
        (error.kind, error.message.as_str())
    );
}

// --- Practice ---

fn practice(convention: &str) -> PracticeRequest {
    PracticeRequest {
        seed: Some("practice".to_string()),
        seats: vec![Seat::South],
        convention: Some(convention.to_string()).filter(|name| !name.is_empty()),
        ..Default::default()
    }
}

#[test]
fn practice_deal_uses_the_convention_from_the_practising_seat() {
    let system = Arc::new(seed("WJ Jassem"));
    let engine = Engine::new(system.clone());
    let targets = system.convention_bids("Stayman");
    assert!(!targets.is_empty());

    for (role, bidder) in [(PracticeRole::Opener, Seat::South), (PracticeRole::Responder, Seat::North)] {
        let request = PracticeRequest {
            role,
            ..practice("stayman")
        };
        let found = engine.deal_for_practice(&request).unwrap().unwrap();
        let auction = bot_auction::run(&system, &found.deal);
        let first = auction
            .choices
            .iter()
            .position(|choice| choice.node.is_some_and(|node| targets.contains(&node)));
        assert_eq!(Some(bidder), first.map(|index| found.deal.dealer.plus(index)));
    }
}

/// Players share seeds, so a seed has to go on giving the deals it gave so far.
#[test]
fn practice_deals_are_the_recorded_ones() {
    let system = Arc::new(seed("WJ Jassem"));
    let engine = Engine::new(system.clone());
    let seat = |letter: char| *Seat::ALL.iter().find(|seat| seat.name().starts_with(letter)).unwrap();

    for line in snapshot("Practice").lines() {
        let (request, expected) = line.split_once('|').unwrap();
        let [seed, index, role, seats, wanted] = request.splitn(5, ' ').collect::<Vec<_>>()[..] else {
            panic!("{line}");
        };
        let value = |kind: &str| wanted.strip_prefix(kind).and_then(|rest| rest.strip_prefix(':'));
        let request = PracticeRequest {
            seed: Some(seed.to_string()),
            index: index.parse().unwrap(),
            seats: seats.chars().map(seat).collect(),
            role: *PracticeRole::ALL.iter().find(|known| known.name() == role).unwrap(),
            opening_id: value("opening").map(|id| id.parse().unwrap()),
            defence_id: value("defence").map(|id| id.parse().unwrap()),
            convention: value("convention").map(str::to_string),
        };

        let found = engine.deal_for_practice(&request).unwrap().unwrap();
        let hands = found.deal.hands.map(write_hand).join(" ");
        let dealt = format!("{} {} {hands}", &found.seat.name()[..1], &found.deal.dealer.name()[..1]);
        assert_eq!(expected, dealt, "{line}");

        let bidder = if request.role == PracticeRole::Opener {
            found.seat
        } else {
            found.seat.partner()
        };
        let practised = |choice: &Choice, maker: Seat| {
            let node = choice.node.filter(|_| maker == bidder);
            node.is_some_and(|node| match &request.convention {
                Some(name) => system.convention_bids(name).contains(&node),
                None => Some(system.node(node).written.node_id) == request.defence_id,
            })
        };
        if let Some(opening) = request.opening_id {
            let opening = system.node(system.find_opening(opening).unwrap());
            assert!(opening.written.matches(found.deal.hand(bidder)));
        } else if wanted != "-" {
            let choices = bot_auction::run(&system, &found.deal).choices;
            let mut made = choices.iter().enumerate();
            assert!(made.any(|(index, choice)| practised(choice, found.deal.dealer.plus(index))));
        }
    }
}

#[test]
fn hand_nobody_can_hold_gives_no_deal() {
    let engine = engine([node("1S").s("7+").h("7+")], []);
    let request = PracticeRequest {
        opening_id: Some(engine.system().node(0).written.node_id),
        ..practice("")
    };
    assert_eq!(Ok(None), engine.deal_for_practice(&request));
}

#[test]
fn practice_request_the_system_cannot_meet_is_refused() {
    let engine = engine([node("1H")], [node("X").after("1H")]);
    let system = engine.system();
    let id = |index| Some(system.node(index).written.node_id);

    let requests = [
        (
            PracticeRequest {
                seats: vec![],
                ..practice("")
            },
            "Nobody",
        ),
        (
            PracticeRequest {
                opening_id: id(0),
                defence_id: id(1),
                ..practice("")
            },
            "cannot be practised in one deal",
        ),
        (
            PracticeRequest {
                opening_id: id(1),
                ..practice("")
            },
            "opening",
        ),
        (
            PracticeRequest {
                defence_id: id(0),
                ..practice("")
            },
            "defence",
        ),
        (practice("Stayman"), "'Stayman'"),
        (practice("?!"), "'?!'"),
    ];
    for (request, reason) in requests {
        let error = engine.deal_for_practice(&request).unwrap_err();
        assert_eq!(ErrorKind::InvalidRequest, error.kind, "{request:?}");
        assert!(error.message.contains(reason), "{}", error.message);
    }
}

#[test]
fn convention_nobody_can_reach_is_not_found() {
    let system = build([node("1H").s("7+").h("7+")], []);
    let wanted = convention::Wanted {
        targets: &[0],
        opening: Some(0),
        defence: None,
    };
    let found = convention::find(
        &system,
        &wanted,
        PracticeRole::Opener,
        &mut DealRandom::from_seed(Some("x")),
        Seat::South,
    );
    assert_eq!(None, found);
}
