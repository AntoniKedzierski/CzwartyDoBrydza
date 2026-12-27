//! The C ABI. Nothing is decided here: a function checks its pointers, calls the engine and copies the answer into the structs of
//! [`layout`]. The C# side is `Cdb.EngineNative/NativeMethods.cs`. The rules, which are also what makes a call safe, are in section 10
//! of `docs/engine-contract.md`.
#![allow(clippy::missing_safety_doc, clippy::too_many_arguments)]

mod convert;
pub mod layout;

use std::ffi::c_void;
use std::sync::Arc;

use uuid::Uuid;

use crate::bidding::auction::Auction;
use crate::bidding::rules::AuctionStatus;
use crate::cards::Hand;
use crate::dds::TrickTable;
use crate::dds::solver::SolverOptions;
use crate::dealing::generator;
use crate::dealing::request::{PracticeRequest, PracticeRole};
use crate::editor::rule::SystemRule;
use crate::editor::{generator as system_generator, validator};
use crate::engine::Engine;
use crate::engine::bot_auction::MAX_CALLS;
use crate::error::{EngineError, ErrorKind};
use crate::host::queue::Outcome;
use crate::host::{Host, Solved};
use crate::seats::Vulnerability;
use crate::system::System;
use crate::system::json;
use convert::*;
use layout::*;

pub const ABI_VERSION: u32 = 2;

pub const OK: i32 = 0;
pub const PANIC: i32 = 100;
pub const BAD_ARGUMENT: i32 = 101;
pub const CANCELLED: i32 = 102;
pub const HOST_CLOSED: i32 = 103;

/// Par contracts, the best of each pair and the contract as played.
const ANALYSED_CONTRACTS: usize = 13;
const PAR_CONTRACTS: usize = 10;

/// Opaque to the caller.
pub struct CdbHost(Arc<Host>);
pub struct CdbSystem(Arc<System>);
pub struct CdbEngine {
    engine: Engine,
    _host: Arc<Host>,
}

/// The texts of one answer, or the message of one error.
pub struct CdbMemory {
    texts: Vec<String>,
    message: Option<String>,
}

/// Called once for every deal accepted by `cdb_solve`. The tricks are 20 numbers, null unless the status is `OK`.
pub type CdbSolved = unsafe extern "C" fn(context: *mut c_void, status: i32, tricks: *const u8, message: CdbText);

#[unsafe(no_mangle)]
pub extern "C" fn cdb_abi_version() -> u32 {
    ABI_VERSION
}

// --- Memory ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_message(memory: *const CdbMemory, message: *mut CdbText) -> i32 {
    if message.is_null() {
        return BAD_ARGUMENT;
    }
    // SAFETY: both pointers were checked, and the memory came from this library.
    unsafe {
        let text = memory.as_ref().and_then(|memory| memory.message.as_deref());
        message.write(text.map_or(NO_TEXT, borrowed));
    }
    OK
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_free_memory(memory: *mut CdbMemory) -> i32 {
    unsafe { free(memory) }
}

unsafe fn free<T>(handle: *mut T) -> i32 {
    quiet(|| {
        if !handle.is_null() {
            // SAFETY: handles are only made by `Box::into_raw`, and the caller gives each back once.
            drop(unsafe { Box::from_raw(handle) });
        }
    })
}

// --- Host ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_open_host(
    workers: i32,
    table_mb: i32,
    maximum_table_mb: i32,
    large_table: u8,
    enabled: u8,
    host: *mut *mut CdbHost,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let host = Output::new(host)?;
        let opened = Host::open(SolverOptions {
            enabled: flag(enabled)?,
            // Negative leaves it to the machine, as zero does.
            max_concurrency: usize::try_from(workers).unwrap_or(0),
            large_table: flag(large_table)?,
            table_mb,
            maximum_table_mb,
        })?;
        host.set(Box::into_raw(Box::new(CdbHost(Arc::new(opened)))));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_close_host(host: *mut CdbHost) -> i32 {
    let closed = quiet(|| {
        // An open engine keeps the host alive, so dropping the handle alone would not stop the workers.
        if let Some(host) = unsafe { host.as_ref() } {
            host.0.close();
        }
    });
    closed.max(unsafe { free(host) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_describe_auction(auction: *const CdbAuction, status: *mut CdbStatus, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let status = Output::new(status)?;
        let (dealer, calls) = convert::auction(given(auction)?)?;
        let described = AuctionStatus::of(&Auction::replay(dealer, &calls)?);
        status.set(CdbStatus {
            contract: write_contract(described.contract),
            lowest_level: described.legal.lowest_level.map(|level| level as u8),
            completed: described.completed.into(),
            can_double: described.legal.can_double.into(),
            can_redouble: described.legal.can_redouble.into(),
        });
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_generate_deals(seed: CdbText, count: i32, deals: *mut CdbDeal, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let count = usize::try_from(count).map_err(|_| Failure::Argument("A negative number of deals was asked for."))?;
        if count > 0 {
            let deals = Output::new(deals)?;
            deals.set_all(generator::generate(count, text(seed)?).iter().map(write_deal));
        }
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_describe_hand(hand: u64, points: *mut i32, high_card_points: *mut i32, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let (points, high_card_points) = (Output::new(points)?, Output::new(high_card_points)?);
        let hand = Hand::from_bits(hand)?;
        points.set(hand.points());
        high_card_points.set(hand.high_card_points());
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_describe_pair(
    deal: *const CdbDeal,
    contract: *const CdbContract,
    points: *mut i32,
    trumps: *mut i32,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let (points, trumps) = (Output::new(points)?, Output::new(trumps)?);
        let strength = convert::deal(given(deal)?)?.pair_strength(&required_contract(given(contract)?)?);
        points.set(strength.0);
        trumps.set(strength.1.unwrap_or(-1));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_score(contract: *const CdbContract, vulnerable: u8, score: *mut i32, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let output = Output::new(score)?;
        let given = given(contract)?;
        if given.tricks > 13 {
            return Err(Failure::Argument("There are only thirteen tricks."));
        }
        output.set(crate::scoring::score(
            &required_contract(given)?,
            given.tricks.into(),
            flag(vulnerable)?,
        ));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_imps(difference: i32, imps: *mut i32, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        Output::new(imps)?.set(crate::scoring::imps(difference));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

// --- Double dummy ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_describe_solver(
    host: *const CdbHost,
    bits: *mut i32,
    cores: *mut i32,
    version: *mut CdbText,
    platform: *mut CdbText,
    details: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let (bits, cores) = (Output::new(bits)?, Output::new(cores)?);
        let (version, platform, details) = (Output::new(version)?, Output::new(platform)?, Output::new(details)?);
        let library = given(host)?.0.describe_solver()?;
        bits.set(library.bits);
        cores.set(library.cores);
        version.set(texts.keep(library.version));
        platform.set(texts.keep(library.platform));
        details.set(texts.keep(library.details));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

/// Who waits for a table.
struct Caller {
    context: *mut c_void,
    solved: CdbSolved,
}

// SAFETY: the caller of `cdb_solve` agrees to be called from another thread, and the context is only handed back.
unsafe impl Send for Caller {}

impl Caller {
    fn tell(self, outcome: Solved) {
        let call = |status, tricks, message| unsafe { (self.solved)(self.context, status, tricks, message) };
        match outcome {
            Outcome::Finished(Ok(table)) => call(OK, table.0.as_flattened().as_ptr(), NO_TEXT),
            Outcome::Finished(Err(error)) => call(error.kind as i32, std::ptr::null(), borrowed(&error.message)),
            Outcome::Panicked => call(PANIC, std::ptr::null(), borrowed("The solver panicked.")),
            Outcome::Cancelled => call(CANCELLED, std::ptr::null(), NO_TEXT),
            Outcome::Closed => call(HOST_CLOSED, std::ptr::null(), NO_TEXT),
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_solve(
    host: *const CdbHost,
    deal: *const CdbDeal,
    context: *mut c_void,
    solved: Option<CdbSolved>,
    ticket: *mut u64,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let ticket = Output::new(ticket)?;
        let deal = convert::deal(given(deal)?)?;
        let solved = solved.ok_or(Failure::Argument("There is nobody to tell the result to."))?;
        let caller = Caller { context, solved };
        ticket.set(given(host)?.0.solve(deal, move |outcome| caller.tell(outcome)));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_cancel(host: *const CdbHost, ticket: u64) -> i32 {
    match unsafe { host.as_ref() } {
        Some(host) => quiet(|| host.0.cancel(ticket)),
        None => BAD_ARGUMENT,
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_analyse(
    host: *const CdbHost,
    tricks: *const u8,
    dealer: u8,
    vulnerability: u8,
    contract: *const CdbContract,
    contracts: *mut CdbContract,
    analysis: *mut CdbAnalysis,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let (contracts, output) = (Output::new(contracts)?, Output::new(analysis)?);
        let table = TrickTable(*given(tricks.cast::<[[u8; 5]; 4]>())?);
        if table.0.as_flattened().iter().any(|&tricks| tricks > 13) {
            return Err(Failure::Argument("There are only thirteen tricks."));
        }
        let vulnerability = Vulnerability::from_number(vulnerability.into()).ok_or(Failure::Argument("There is no such vulnerability."))?;
        let contract = contract.as_ref().map_or(Ok(None), convert::contract)?;

        let analysis = given(host)?.0.analyse(&table, seat(dealer)?, vulnerability, contract.as_ref())?;
        let mut listed = [NO_CONTRACT; ANALYSED_CONTRACTS];
        let par = analysis.par.contracts.iter().take(PAR_CONTRACTS);
        let rest = [analysis.best[0], analysis.best[1], analysis.played];
        for (place, &contract) in listed.iter_mut().zip(par) {
            *place = write_solved(Some(contract));
        }
        for (place, contract) in listed[PAR_CONTRACTS..].iter_mut().zip(rest) {
            *place = write_solved(contract);
        }

        let down: [[i8; 5]; 4] = analysis.down.map(|row| row.map(|down| down.map_or(-1, |down| down as i8)));
        output.set(CdbAnalysis {
            par_score: analysis.par.score,
            lost: analysis
                .differences
                .map(|difference| difference.map_or(0, |difference| difference.points)),
            miss: analysis
                .differences
                .map(|difference| difference.map_or(0, |difference| difference.reason as u8)),
            par_count: analysis.par.contracts.len().min(PAR_CONTRACTS) as u8,
            down: std::array::from_fn(|index| down[index / 5][index % 5]),
        });
        contracts.set_all(listed);
        Ok(())
    };
    unsafe { answer(memory, body) }
}

// --- System ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_load_system(
    document: CdbText,
    system: *mut *mut CdbSystem,
    name: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let (output, name) = (Output::new(system)?, Output::new(name)?);
        let system = System::load(required(document)?)?;
        name.set(texts.keep(system.name()));
        output.set(Box::into_raw(Box::new(CdbSystem(Arc::new(system)))));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_close_system(system: *mut CdbSystem) -> i32 {
    unsafe { free(system) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_dump_system(
    system: *const CdbSystem,
    indented: u8,
    document: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let document = Output::new(document)?;
        document.set(texts.keep(given(system)?.0.dump(flag(indented)?)));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_find_bid(
    system: *const CdbSystem,
    defence: u8,
    node_id: *const u8,
    node: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let node = Output::new(node)?;
        let (system, id) = (&given(system)?.0, Uuid::from_bytes(*given(node_id.cast())?));
        let found = if flag(defence)? {
            system.find_defence(id)
        } else {
            system.find_opening(id)
        };
        let written = found.map(|index| json::dump(&system.node(index).written, false));
        node.set(texts.keep_some(written));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_has_convention(system: *const CdbSystem, name: CdbText, found: *mut u8, memory: *mut *mut CdbMemory) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let found = Output::new(found)?;
        let bids = given(system)?.0.convention_bids(required(name)?);
        found.set((!bids.is_empty()).into());
        Ok(())
    };
    unsafe { answer(memory, body) }
}

// --- Engine ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_open_engine(
    host: *const CdbHost,
    system: *const CdbSystem,
    engine: *mut *mut CdbEngine,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let output = Output::new(engine)?;
        let engine = CdbEngine {
            engine: Engine::new(given(system)?.0.clone()),
            _host: given(host)?.0.clone(),
        };
        output.set(Box::into_raw(Box::new(engine)));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_close_engine(engine: *mut CdbEngine) -> i32 {
    unsafe { free(engine) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_next_call(
    engine: *const CdbEngine,
    hand: u64,
    auction: *const CdbAuction,
    decision: *mut CdbDecision,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let output = Output::new(decision)?;
        let (dealer, calls) = convert::auction(given(auction)?)?;
        let decision = given(engine)?.engine.next_call(Hand::from_bits(hand)?, dealer, &calls)?;
        output.set(write_decision(decision, texts)?);
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_bid_out(
    engine: *const CdbEngine,
    deal: *const CdbDeal,
    decisions: *mut CdbDecision,
    count: *mut i32,
    contract: *mut CdbContract,
    failure: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let (decisions, count) = (Output::new(decisions)?, Output::new(count)?);
        let (contract, failure) = (Output::new(contract)?, Output::new(failure)?);

        let result = given(engine)?.engine.bid_out(&convert::deal(given(deal)?)?);
        let written = result
            .calls
            .into_iter()
            .take(MAX_CALLS)
            .map(|decision| write_decision(decision, texts));
        let written = written.collect::<Result<Vec<_>, _>>()?;

        count.set(written.len() as i32);
        decisions.set_all(written);
        contract.set(write_contract(result.contract));
        failure.set(texts.keep_some(result.error));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_explain(
    engine: *const CdbEngine,
    auction: *const CdbAuction,
    meaning: *mut CdbDecision,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let output = Output::new(meaning)?;
        let (dealer, calls) = convert::auction(given(auction)?)?;
        let meaning = given(engine)?.engine.explain(dealer, &calls)?;
        output.set(CdbDecision {
            explanation: texts.keep(meaning.explanation),
            convention: NO_TEXT,
            node_id: [0; 16],
            from_system: meaning.from_system.into(),
            call: 0,
        });
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_check(
    engine: *const CdbEngine,
    hand: u64,
    auction: *const CdbAuction,
    wrong: *mut u8,
    promised: *mut CdbText,
    suggested: *mut CdbDecision,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let (wrong, promised, suggested) = (Output::new(wrong)?, Output::new(promised)?, Output::new(suggested)?);
        let (dealer, calls) = convert::auction(given(auction)?)?;
        let Some(warning) = given(engine)?.engine.check(Hand::from_bits(hand)?, dealer, &calls)? else {
            wrong.set(0);
            return Ok(());
        };

        let decision = warning.suggested.map(|decision| write_decision(decision, texts)).transpose()?;
        wrong.set(if decision.is_some() { 1 } else { 2 });
        promised.set(texts.keep_some(warning.promised));
        if let Some(decision) = decision {
            suggested.set(decision);
        }
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_opening_lead(
    engine: *const CdbEngine,
    hand: u64,
    auction: *const CdbAuction,
    card: *mut u8,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let output = Output::new(card)?;
        let (dealer, calls) = convert::auction(given(auction)?)?;
        let card = given(engine)?.engine.opening_lead(Hand::from_bits(hand)?, dealer, &calls)?;
        output.set(card.index() as u8);
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_deal_for_practice(
    engine: *const CdbEngine,
    practice: *const CdbPractice,
    found: *mut u8,
    deal: *mut CdbDeal,
    seat: *mut u8,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |_: &mut Texts| unsafe {
        let (found, deal, seat) = (Output::new(found)?, Output::new(deal)?, Output::new(seat)?);
        let practice = given(practice)?;
        let seats = practice
            .seats
            .get(..practice.seat_count.into())
            .ok_or(Failure::Argument("There are only four seats."))?;
        let request = PracticeRequest {
            seed: text(practice.seed)?.map(str::to_string),
            index: practice.index,
            seats: seats.iter().map(|&number| convert::seat(number)).collect::<Checked<_>>()?,
            role: PracticeRole::from_number(practice.role.into()).ok_or(Failure::Argument("There is no such role."))?,
            opening_id: flag(practice.has_opening)?.then(|| Uuid::from_bytes(practice.opening_id)),
            defence_id: flag(practice.has_defence)?.then(|| Uuid::from_bytes(practice.defence_id)),
            convention: text(practice.convention)?.map(str::to_string),
        };

        let dealt = given(engine)?.engine.deal_for_practice(&request)?;
        found.set(dealt.is_some().into());
        if let Some(dealt) = dealt {
            deal.set(write_deal(&dealt.deal));
            seat.set(dealt.seat as u8);
        }
        Ok(())
    };
    unsafe { answer(memory, body) }
}

// --- Editor ---

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_generate_system(
    document: CdbText,
    rules: CdbText,
    system: *mut CdbText,
    conflicts: *mut CdbText,
    memory: *mut *mut CdbMemory,
) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let (system, conflicts) = (Output::new(system)?, Output::new(conflicts)?);
        let current = json::read(required(document)?)?;
        let rules: Vec<SystemRule> = serde_json::from_str(required(rules)?)
            .map_err(|error| EngineError::new(ErrorKind::InvalidSystem, format!("The rules are not valid JSON: {error}")))?;

        let (generated, found) = system_generator::regenerate(&current, rules);
        system.set(texts.keep(json::dump(&generated, false)));
        conflicts.set(texts.keep(json::dump(&found, false)));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cdb_validate_system(document: CdbText, issues: *mut CdbText, memory: *mut *mut CdbMemory) -> i32 {
    let body = |texts: &mut Texts| unsafe {
        let issues = Output::new(issues)?;
        issues.set(texts.keep(json::dump(&validator::validate(&json::read(required(document)?)?), false)));
        Ok(())
    };
    unsafe { answer(memory, body) }
}

#[cfg(test)]
mod tests {
    use std::ptr::{null, null_mut};
    use std::sync::mpsc::{Sender, channel};
    use std::time::Duration;

    use super::*;

    fn message(memory: *mut CdbMemory) -> Option<String> {
        let mut message = NO_TEXT;
        unsafe {
            assert_eq!(OK, cdb_message(memory, &mut message));
            let copy = text(message).ok().unwrap().map(str::to_string);
            assert_eq!(OK, cdb_free_memory(memory));
            copy
        }
    }

    fn open_host(enabled: u8) -> *mut CdbHost {
        let (mut host, mut memory) = (null_mut(), null_mut());
        assert_eq!(OK, unsafe { cdb_open_host(1, 32, 128, 0, enabled, &mut host, &mut memory) });
        assert!(memory.is_null());
        host
    }

    #[test]
    fn errors_have_a_message_and_leave_the_outputs_alone() {
        let (mut system, mut name, mut memory) = (null_mut(), NO_TEXT, null_mut());
        unsafe {
            assert_eq!(
                ErrorKind::InvalidSystem as i32,
                cdb_load_system(borrowed("{"), &mut system, &mut name, &mut memory)
            );
            assert!(message(memory).unwrap().contains("not valid JSON"));
            assert!(system.is_null() && name.ptr.is_null());

            assert_eq!(BAD_ARGUMENT, cdb_load_system(NO_TEXT, &mut system, &mut name, &mut memory));
            assert!(message(memory).is_some());
            assert_eq!(BAD_ARGUMENT, cdb_load_system(borrowed("{}"), null_mut(), &mut name, &mut memory));
            assert!(message(memory).is_some());
            assert_eq!(BAD_ARGUMENT, cdb_describe_auction(null(), null_mut(), null_mut()));
        }
    }

    #[test]
    fn a_panic_does_not_cross_the_boundary() {
        let mut memory = null_mut();
        assert_eq!(PANIC, unsafe { answer(&mut memory, |_| panic!("on purpose")) });
        assert_eq!(Some("The engine panicked: on purpose".to_string()), message(memory));
    }

    #[test]
    fn nothing_can_be_freed() {
        unsafe {
            assert_eq!(OK, cdb_free_memory(null_mut()));
            assert_eq!(OK, cdb_close_host(null_mut()));
            assert_eq!(OK, cdb_close_system(null_mut()));
            assert_eq!(OK, cdb_close_engine(null_mut()));
        }
    }

    unsafe extern "C" fn send_on(context: *mut c_void, status: i32, tricks: *const u8, _: CdbText) {
        let sender = unsafe { Box::from_raw(context.cast::<Sender<(i32, bool)>>()) };
        sender.send((status, !tricks.is_null())).unwrap();
    }

    #[test]
    fn everyone_who_waits_for_a_table_is_told_once() {
        let mut deals = [write_deal(&generator::generate(1, Some("ffi"))[0]); 1];
        let (sender, receiver) = channel::<(i32, bool)>();
        let solve = |host: *mut CdbHost, deal: *const CdbDeal| {
            let (mut ticket, mut memory) = (0, null_mut());
            let context = Box::into_raw(Box::new(sender.clone())).cast();
            assert_eq!(OK, unsafe {
                cdb_solve(host, deal, context, Some(send_on), &mut ticket, &mut memory)
            });
            ticket
        };
        let next = || receiver.recv_timeout(Duration::from_secs(20)).unwrap();

        let host = open_host(1);
        solve(host, &deals[0]);
        assert_eq!((OK, true), next());

        // The first keeps the only worker busy, so the second is still waiting.
        solve(host, &deals[0]);
        let waiting = solve(host, &deals[0]);
        unsafe { cdb_cancel(host, waiting) };
        let mut told = [next(), next()];
        told.sort();
        assert_eq!([(OK, true), (CANCELLED, false)], told);

        solve(host, &deals[0]);
        solve(host, &deals[0]);
        assert_eq!(OK, unsafe { cdb_close_host(host) });
        let mut told = [receiver.try_recv().unwrap(), receiver.try_recv().unwrap()];
        told.sort();
        assert_eq!((HOST_CLOSED, false), told[1]);

        let host = open_host(0);
        solve(host, &deals[0]);
        assert_eq!((ErrorKind::SolverUnavailable as i32, false), next());

        deals[0].hands[0] = 0;
        let (mut ticket, mut memory) = (0, null_mut());
        let refused = unsafe { cdb_solve(host, &deals[0], null_mut(), Some(send_on), &mut ticket, &mut memory) };
        assert_eq!(ErrorKind::InvalidHand as i32, refused);
        assert!(message(memory).is_some());
        assert_eq!(OK, unsafe { cdb_close_host(host) });
        assert!(receiver.try_recv().is_err());
    }
}
