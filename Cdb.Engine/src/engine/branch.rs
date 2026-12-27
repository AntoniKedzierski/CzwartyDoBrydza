//! Where the pair is in the tree, and natural bidding after it. C#: `SystemBranch.cs`, `ExtendedSystemBranch.cs`, `SystemBranchHelper.cs`,
//! `SystemBranchResponse.cs`.

use super::Choice;
use super::evaluation::HandEvaluation;
use crate::bidding::auction::Auction;
use crate::bidding::call::{Bid, BidColor, MadeCall};
use crate::cards::Hand;
use crate::seats::Seat;
use crate::system::System;
use crate::system::tree::{NodeIndex, Step};

/// What a branch looks at while it chooses.
#[derive(Clone, Copy)]
pub struct Table<'a> {
    pub system: &'a System,
    pub auction: &'a Auction,
    pub hand: Hand,
    pub seat: Seat,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Branch {
    /// The last call of the pair that the tree explains.
    pub head: NodeIndex,
    pub game_forcing: bool,
    /// The newest call made outside the system. With one, the pair is off the tree (Q7).
    pub off_system: Option<Bid>,
}

impl Branch {
    pub fn new(head: NodeIndex) -> Branch {
        Branch {
            head,
            game_forcing: false,
            off_system: None,
        }
    }

    pub fn left_with(&self, bid: Bid) -> Branch {
        Branch {
            off_system: Some(bid),
            ..self.clone()
        }
    }

    fn moved_to(&self, system: &System, head: NodeIndex) -> Branch {
        Branch {
            head,
            game_forcing: self.game_forcing || system.node(head).written.game_forcing,
            off_system: None,
        }
    }

    /// The branches this one becomes with partner's call.
    pub fn after_partner(&self, system: &System, made: MadeCall) -> Vec<Branch> {
        let mut sequence: Vec<_> = system.path(self.head).into_iter().map(Step::Node).collect();
        sequence.push(Step::Call(made));

        let heads = system.sequence_heads(&sequence);
        if heads.is_empty() {
            return vec![self.left_with(made.bid)];
        }

        let id = |node: NodeIndex| system.node(node).written.node_id;
        let next = &system.node(self.head).next;
        let on_the_way = heads.into_iter().filter(|&head| next.iter().any(|&node| id(node) == id(head)));
        on_the_way.map(|head| self.moved_to(system, head)).collect()
    }

    /// The branches this one becomes when its own seat makes the call. None when the system does not have it here.
    pub fn after_own(&self, system: &System, made: MadeCall) -> Vec<Branch> {
        if self.off_system.is_some() {
            return Vec::new();
        }

        let next = system.node(self.head).next.iter().copied();
        let same: Vec<_> = next.filter(|&node| system.node(node).bid.accepts(made.bid)).collect();
        let heads = system.filter_by_interjection(&same, made.interjection);
        heads.into_iter().map(|head| self.moved_to(system, head)).collect()
    }

    /// Chooses the next call and becomes the branch that has it. None when the branch has nothing to say.
    fn choose(&mut self, table: Table, confusing: &[Bid]) -> Result<Option<Choice>, String> {
        let choice = match self.off_system {
            Some(last) => self.answer_off_system(table, last),
            None => {
                let choice = self.answer(table)?;
                choice.map(|choice| match choice.node {
                    None if is_confusing(choice.bid, confusing) => Choice::pass("Odzywka naturalna anulowana, gdyż myliła się z systemem."),
                    _ => choice,
                })
            }
        };

        if let Some(choice) = &choice {
            match choice.node {
                Some(node) => *self = self.moved_to(table.system, node),
                None => self.off_system = Some(choice.bid),
            }
        }
        Ok(choice)
    }

    fn answer(&mut self, table: Table) -> Result<Option<Choice>, String> {
        let system = table.system;
        let mut matching = system.filter_by_interjection(&system.node(self.head).next, table.auction.interjection());
        matching.retain(|&index| system.node(index).written.matches(table.hand) && system.matches_path(index, table.hand));

        let legal = matching
            .iter()
            .copied()
            .filter(|&index| table.auction.allows(system.node(index).bid));
        let best = legal.min_by(|&left, &right| {
            let rank = |index: NodeIndex| {
                let written = &system.node(index).written;
                (written.priority, !written.is_preferred, written.convention.is_none())
            };
            rank(left)
                .cmp(&rank(right))
                .then_with(|| system.node(left).bid.compare(&system.node(right).bid))
        });
        if let Some(best) = best {
            return Ok(Some(Choice::from_system(system, best)));
        }

        let combined = system.evaluate(self.head).combine(table.hand);
        if let Some(settled) = system.settled_color(self.head) {
            let choice = bid_settled_color(table, &combined, settled)?;
            let forced = if choice.bid.is_pass() {
                self.forced_bid(table, &combined)
            } else {
                None
            };
            return Ok(Some(forced.unwrap_or(choice)));
        }

        // The system had an answer, but the opponents took the room away.
        if !matching.is_empty() {
            let supported = combined.weak_support().filter(|&color| table.auction.lowest_level(color) <= 2);
            return Ok(supported.map(|color| Choice::natural(Bid::submit(2, color), "Bezpieczne pokazanie poparcia na niskim poziomie.")));
        }

        if let Some(correction) = self.correct_game(table, &combined) {
            return Ok(Some(correction));
        }
        Ok(self.claim_game(table, &combined).or_else(|| self.invite_to_game(table, &combined)))
    }

    fn claim_game(&mut self, table: Table, combined: &HandEvaluation) -> Option<Choice> {
        let (color, reason) = if let Some(color) = combined.color_contract() {
            (color, "Zgłoszenie pasującego koloru.")
        } else if combined.can_claim_no_trump() {
            (BidColor::NoTrump, "Zgłoszenie BA (brak możliwości gry kolorowej).")
        } else {
            return self.forced_bid(table, combined);
        };

        if table.auction.can_double(table.seat) {
            return Some(Choice::natural(Bid::DOUBLE, "Kontra na mięso."));
        }

        self.game_forcing = false;
        if table.auction.at_game_level() {
            return Some(Choice::pass("Już robimy grę."));
        }
        let level = table.auction.lowest_level(color).max(color.game_level());
        Some(Choice::natural(Bid::submit(level, color), reason))
    }

    fn invite_to_game(&mut self, table: Table, combined: &HandEvaluation) -> Option<Choice> {
        // Out of reach it is a pass, and the invitation in a suit is never tried (Q4).
        if combined.should_invite_to_no_trump() {
            return Some(lowest_up_to(table, BidColor::NoTrump, 2, "Inwit do gry BA."));
        }

        match combined.color_invitation() {
            Some(color) if color.is_major() => Some(lowest_up_to(table, color, 3, "Zaproszenie do gry w kolor starszy.")),
            Some(color) => Some(lowest_up_to(table, color, 4, "Zaproszenie do gry w kolor młodszy.")),
            None => self.forced_bid(table, combined),
        }
    }

    /// What to play instead of a game that has been bid in the wrong color.
    fn correct_game(&self, table: Table, combined: &HandEvaluation) -> Option<Choice> {
        if !table.system.node(self.head).bid.makes_game() {
            return None;
        }

        let (_, contract) = table.auction.last_submit()?;
        let accepted = match contract.color.suit() {
            Some(suit) => combined.good_to_play(suit),
            None => combined.fits_no_trump(),
        };
        let best = combined.best_suit();
        let color = BidColor::from(best.color);
        if accepted || color == contract.color || contract.color == BidColor::NoTrump && best.count < 9 {
            return None;
        }

        let reason = "Obecnie licytowany kolor nie nadawał się do zostawienia na poziomie gry.";
        Some(game_or_pass(table, color, reason))
    }

    fn forced_bid(&mut self, table: Table, combined: &HandEvaluation) -> Option<Choice> {
        if self.game_forcing {
            self.game_forcing = false;
            return (!table.auction.at_game_level()).then(|| lowest(table, combined.find_fit(), "GF - inwit z najlepszy kolor."));
        }

        let forcing = self.off_system.is_none() && table.system.node(self.head).written.one_round_forcing;
        (forcing && table.auction.interjection().is_none()).then(|| {
            let reason = "Forsing na jedno okrążenie - własny kolor na najniższym możliwym poziomie.";
            lowest(table, table.hand.longest_color().into(), reason)
        })
    }

    fn answer_off_system(&mut self, table: Table, last: Bid) -> Option<Choice> {
        // The head may be this seat's own bid, whose promises are then counted as partner's (Q6).
        let combined = table.system.evaluate(self.head).combine(table.hand);

        // A bid of game invites only when it changes a game already bid.
        let invites = last.is_submit() && (!last.makes_game() || table.system.node(self.head).bid.makes_game());
        let answer = match last.color {
            _ if !invites => None,
            BidColor::NoTrump => answer_no_trump_invitation(table, &combined),
            color => answer_color_invitation(table, &combined, color),
        };
        answer.or_else(|| self.forced_bid(table, &combined))
    }
}

fn answer_no_trump_invitation(table: Table, combined: &HandEvaluation) -> Option<Choice> {
    if combined.fits_no_trump() {
        return Some(game_or_pass(table, BidColor::NoTrump, "Akceptacja inwitu do BA."));
    }
    if let Some(color) = combined.color_contract() {
        return Some(game_or_pass(table, color, "Zagranie gry w kolor."));
    }

    let color = combined.color_invitation()?;
    let limits = [(25, if color.is_major() { 3 } else { 4 }), (23, 3), (21, 2)];
    let &(_, limit) = limits.iter().find(|(points, _)| combined.points.surely_at_least(*points))?;
    Some(lowest_up_to(table, color, limit, "Zaproponowanie gry w kolor."))
}

fn answer_color_invitation(table: Table, combined: &HandEvaluation, proposed: BidColor) -> Option<Choice> {
    if proposed.suit().is_some_and(|suit| combined.good_to_play(suit)) {
        return Some(game_or_pass(table, proposed, "Zaakceptowanie inwitu."));
    }
    if combined.can_claim_no_trump() {
        return Some(game_or_pass(table, BidColor::NoTrump, "Po prostu wychodzi BA z punktów."));
    }
    if combined.should_invite_to_no_trump() {
        let reason = "Propozycja BA, gdyż nie można zaakceptować inwitu do gry kolorowej.";
        return Some(lowest_up_to(table, BidColor::NoTrump, 2, reason));
    }

    let color = combined
        .color_invitation()
        .filter(|&color| color != proposed && combined.points.surely_at_least(25))?;
    Some(if color.is_major() {
        lowest_up_to(table, color, 3, "Propozycja gry w inny kolor starszy.")
    } else {
        lowest_up_to(table, color, 4, "Propozycja gry w inny kolor młodszy.")
    })
}

fn bid_settled_color(table: Table, combined: &HandEvaluation, settled: BidColor) -> Result<Choice, String> {
    let suit = settled.suit().ok_or("Invalid color")?;
    if combined.good_to_play(suit) {
        return Ok(game_or_pass(table, settled, "Zgłoszenie gry w kolor ustalony w licytacji."));
    }

    // The first bid of the auction and not the last, which is hardly what was meant (Q3).
    if let Some((index, first)) = table.auction.first_submit()
        && first.color == settled
    {
        return Ok(if table.auction.bidder(index).pair() == table.seat.pair() {
            Choice::pass(format!("Ustalony kolor '{}' nie nadaje się do grania.", settled.name()))
        } else {
            Choice::natural(Bid::DOUBLE, "Co oni robią? To nasz kontrakt.")
        });
    }

    let reason = format!(
        "W licytacji ustalono kolor '{}', ale z puntków wychodzi, że nie da się tego grać. Zgłoszono go na najniższym możliwym poziomie.",
        settled.name()
    );
    Ok(lowest(table, settled, reason))
}

/// Can go past the seven level, which the engine then refuses as illegal (Q5).
fn lowest(table: Table, color: BidColor, reason: impl Into<String>) -> Choice {
    Choice::natural(Bid::submit(table.auction.lowest_level(color), color), reason)
}

fn lowest_up_to(table: Table, color: BidColor, limit: i32, reason: &str) -> Choice {
    let level = table.auction.lowest_level(color);
    if level > limit {
        let color = color.name();
        return Choice::pass(format!("Nie można zgłosić {level}{color}, gdyż limit wynosił {limit}{color}."));
    }
    Choice::natural(Bid::submit(level, color), reason)
}

fn game_or_pass(table: Table, color: BidColor, reason: &str) -> Choice {
    let game = color.game_level();
    if table.auction.lowest_level(color) > game {
        Choice::pass(reason)
    } else {
        Choice::natural(Bid::submit(game, color), reason)
    }
}

fn is_confusing(bid: Bid, confusing: &[Bid]) -> bool {
    confusing.iter().any(|known| known.code() == bid.code() && known.accepts(bid))
}

/// Every branch says what it would, and they have to agree. The branches that said something are left.
pub fn choose_together(branches: Vec<Branch>, table: Table) -> Result<(Vec<Branch>, Option<Choice>), String> {
    let Some(first) = branches.first() else {
        return Ok((branches, None));
    };
    check_same_path(table.system, &branches)?;

    let path: Vec<_> = table.system.path(first.head).into_iter().map(Step::Node).collect();
    let system_bids = table.system.next_of(&table.system.sequence_heads(&path));
    let confusing: Vec<_> = system_bids
        .into_iter()
        .map(|node| table.system.node(node).bid)
        .filter(|&bid| table.auction.allows(bid))
        .collect();

    let mut left = Vec::with_capacity(branches.len());
    let mut choices: Vec<Choice> = Vec::with_capacity(branches.len());
    for mut branch in branches {
        let Some(choice) = branch.choose(table, &confusing)? else {
            continue;
        };
        // The very same node twice breaks a dictionary in C# (Q18).
        if choice.node.is_some() && choices.iter().any(|other| other.node == choice.node) {
            return Err(format!("An item with the same key has already been added. Key: {}", choice.bid));
        }
        left.push(branch);
        choices.push(choice);
    }

    let from_system = choices.iter().filter(|choice| choice.node.is_some()).count();
    if from_system == 0 {
        let cheapest = choices.into_iter().min_by(|left, right| left.bid.compare(&right.bid));
        return Ok((left, cheapest));
    }
    if from_system < choices.len() {
        let written = choices.iter().map(|choice| {
            if choice.node.is_some() {
                choice.bid.to_string()
            } else {
                format!("({})", choice.bid)
            }
        });
        return Err(format!(
            "Some branches are system, some are natural: {}",
            written.collect::<Vec<_>>().join("·")
        ));
    }

    let first = choices[0].bid;
    let agrees = |bid: Bid| bid.is_pass() && first.is_pass() || bid.color == first.color && bid.level == first.level;
    if choices.iter().all(|choice| agrees(choice.bid)) {
        return Ok((left, choices.into_iter().next()));
    }
    let written = choices
        .iter()
        .map(|choice| format!("{}: {}", choice.bid, choice.explanation.as_deref().unwrap_or_default()));
    Err(format!(
        "Multiple tree branches possible: {}",
        written.collect::<Vec<_>>().join("\n\r")
    ))
}

fn check_same_path(system: &System, branches: &[Branch]) -> Result<(), String> {
    let paths: Vec<_> = branches.iter().map(|branch| system.path(branch.head)).collect();
    let single = |node: NodeIndex| system.node(node).written.interjection.as_ref().map(|bid| bid.bid());

    for path in &paths[1..] {
        if path.len() != paths[0].len() {
            return Err("Invalid path length.".to_string());
        }
        for (index, (&one, &other)) in paths[0].iter().zip(path).enumerate() {
            let same_interjection = match (single(one), single(other)) {
                (None, None) => true,
                (Some(left), Some(right)) => left.accepts(right),
                _ => false,
            };
            if !same_interjection || !system.node(one).bid.accepts(system.node(other).bid) {
                // C# writes the type of the list and not what is in it.
                let list = "System.Collections.Generic.List`1[Model.Bidding.Bids.InterruptedBid]";
                return Err(format!("Paths: {list} and {list} are different at {} position.", index + 1));
            }
        }
    }
    Ok(())
}
