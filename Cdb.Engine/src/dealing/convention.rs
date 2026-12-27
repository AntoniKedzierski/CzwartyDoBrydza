//! A deal on which the bots use a given convention. C#: `Dealing/ConventionDealer.cs`.

use std::time::{Duration, Instant};

use super::generator::Deal;
use super::practice;
use super::random::DealRandom;
use super::request::PracticeRole;
use crate::engine::bot_auction;
use crate::seats::Seat;
use crate::system::System;
use crate::system::tree::NodeIndex;

const MAX_ATTEMPTS: usize = 20_000;
const TIME_LIMIT: Duration = Duration::from_secs(4);

/// Share of tries dealt to fit an opening or a defence the convention lives under.
const AIMED_SHARE: f64 = 0.75;

/// What has to come up in the auction.
pub struct Wanted<'a> {
    pub targets: &'a [NodeIndex],
    pub opening: Option<NodeIndex>,
    pub defence: Option<NodeIndex>,
}

/// Bids whole deals out until one of the targets comes up, and turns that deal so that the seat is the one who bids it, or who has
/// to answer it. None when nothing was found within the limits.
pub fn find(system: &System, wanted: &Wanted, role: PracticeRole, random: &mut DealRandom, seat: Seat) -> Option<Deal> {
    // A bid to deal for, and which seat gets it, counted from the dealer.
    let forced = wanted.opening.map(|node| (node, 0)).or(wanted.defence.map(|node| (node, 1)));
    let aims = forced.map_or_else(|| aims_for(system, wanted.targets), |aim| vec![aim]);
    let started = Instant::now();

    for _ in 0..MAX_ATTEMPTS {
        if started.elapsed() >= TIME_LIMIT {
            return None;
        }

        let dealer = Seat::North.plus(random.next(4));
        let aimed = !aims.is_empty() && (forced.is_some() || random.next_double() < AIMED_SHARE);
        let aim = if aimed { Some(aims[random.next(aims.len())]) } else { None };

        let target = aim.map(|(node, _)| &system.node(node).written);
        let holder = dealer.plus(aim.map_or(0, |(_, places)| places));
        let Some(hands) = practice::deal(random, target, holder) else {
            // The ranges of the bid contradict each other. When the player chose it, no try can do better.
            if forced.is_some() {
                return None;
            }
            continue;
        };

        let deal = Deal { dealer, hands };
        let Some(bidder) = target_bidder(system, wanted, &deal) else {
            continue;
        };

        let focus = if role == PracticeRole::Opener { bidder } else { bidder.partner() };
        let turn = (seat as usize + 4 - focus as usize) % 4;
        let turned = deal.turned(turn);
        if target_bidder(system, wanted, &turned) == Some(bidder.plus(turn)) {
            return Some(turned);
        }
    }
    None
}

/// Who makes the first bid out of the targets, with the opening and the defence where they should be.
fn target_bidder(system: &System, wanted: &Wanted, deal: &Deal) -> Option<Seat> {
    let auction = bot_auction::run(system, deal);
    if auction.error.is_some() {
        return None;
    }

    let choices = &auction.choices;
    if wanted.opening.is_some() && choices.iter().find(|choice| !choice.bid.is_pass())?.node != wanted.opening {
        return None;
    }

    let from = match wanted.defence {
        Some(_) => choices.iter().position(|choice| choice.node == wanted.defence)?,
        None => 0,
    };
    let is_target = |index: &usize| choices[*index].node.is_some_and(|node| wanted.targets.contains(&node));
    (from..choices.len()).find(is_target).map(|index| deal.dealer.plus(index))
}

/// The openings the targets hang under go to the dealer, the defences to the player after him.
fn aims_for(system: &System, targets: &[NodeIndex]) -> Vec<(NodeIndex, usize)> {
    let mut tops = Vec::new();
    for &target in targets {
        let top = system.path(target)[0];
        if !tops.contains(&top) {
            tops.push(top);
        }
    }

    let openings = tops
        .iter()
        .copied()
        .filter(|top| system.openings().contains(top))
        .map(|top| (top, 0));
    let is_defence = |top: &NodeIndex| system.find_defence(system.node(*top).written.node_id) == Some(*top);
    let defences = tops.iter().copied().filter(is_defence).map(|top| (top, 1));
    openings.chain(defences).collect()
}
