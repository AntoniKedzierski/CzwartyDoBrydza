//! A deal to practise on. C#: `Cdb.EngineLegacy/PracticeDealing.cs`.

use uuid::Uuid;

use super::convention::{self, Wanted};
use super::generator::Deal;
use super::practice;
use super::random::DealRandom;
use crate::error::{EngineError, ErrorKind};
use crate::numbered::numbered;
use crate::seats::Seat;
use crate::system::System;
use crate::system::tree::NodeIndex;

numbered!(PracticeRole { Opener, Responder });

#[derive(Clone, Debug, Default)]
pub struct PracticeRequest {
    pub seed: Option<String>,
    pub index: i32,
    pub seats: Vec<Seat>,
    pub role: PracticeRole,
    pub opening_id: Option<Uuid>,
    pub defence_id: Option<Uuid>,
    pub convention: Option<String>,
}

/// The seat is the practising one the deal is about.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PracticeDeal {
    pub deal: Deal,
    pub seat: Seat,
}

pub fn deal(system: &System, request: &PracticeRequest) -> Result<Option<PracticeDeal>, EngineError> {
    if request.seats.is_empty() {
        return Err(invalid("Nobody is practising."));
    }
    if request.opening_id.is_some() && request.defence_id.is_some() {
        return Err(invalid("An opening and a defence cannot be practised in one deal."));
    }

    let opening = find(request.opening_id, |id| system.find_opening(id), "opening")?;
    let defence = find(request.defence_id, |id| system.find_defence(id), "defence")?;
    let mut random = DealRandom::for_deal(request.seed.as_deref(), request.index);

    // Drawn before the cards and only when there is a choice, or a seed would stop giving the deals it gave so far.
    let seat = match request.seats[..] {
        [seat] => seat,
        _ => request.seats[random.next(request.seats.len())],
    };

    let convention = request.convention.as_deref().filter(|name| !name.trim().is_empty());
    if convention.is_some() || defence.is_some() {
        let targets = match convention {
            Some(name) => system.convention_bids(name),
            None => defence.into_iter().collect(),
        };
        if targets.is_empty() {
            return Err(invalid(format!(
                "The system has no convention '{}'.",
                convention.unwrap_or_default()
            )));
        }

        let wanted = Wanted {
            targets: &targets,
            opening,
            defence,
        };
        let found = convention::find(system, &wanted, request.role, &mut random, seat);
        return Ok(found.map(|deal| PracticeDeal { deal, seat }));
    }

    let bidder = if request.role == PracticeRole::Responder {
        seat.partner()
    } else {
        seat
    };
    let hands = practice::deal(&mut random, opening.map(|node| &system.node(node).written), bidder);
    let dealer = Seat::ALL[(request.index & 3) as usize];
    Ok(hands.map(|hands| PracticeDeal {
        deal: Deal { dealer, hands },
        seat,
    }))
}

fn find(id: Option<Uuid>, find: impl Fn(Uuid) -> Option<NodeIndex>, kind: &str) -> Result<Option<NodeIndex>, EngineError> {
    match id {
        Some(id) => find(id).map(Some).ok_or_else(|| invalid(format!("The system has no {kind} {id}."))),
        None => Ok(None),
    }
}

fn invalid(message: impl Into<String>) -> EngineError {
    EngineError::new(ErrorKind::InvalidRequest, message)
}
