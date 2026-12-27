//! The C ABI. Nothing is decided here: a function checks its pointers, calls the engine and copies the answer into the structs of
//! [`layout`]. The C# side is `Cdb.EngineNative/NativeMethods.cs`. The rules are in section 10 of `docs/engine-contract.md`.

pub mod layout;

use layout::*;
use std::ffi::c_void;

pub const ABI_VERSION: u32 = 1;

pub const OK: i32 = 0;
pub const PANIC: i32 = 100;
pub const BAD_ARGUMENT: i32 = 101;
pub const CANCELLED: i32 = 102;
pub const HOST_CLOSED: i32 = 103;
pub const NOT_IMPLEMENTED: i32 = 199;

/// Opaque to the caller. `CdbMemory` holds the texts of one answer, or the message of one error.
pub struct CdbHost;
pub struct CdbSystem;
pub struct CdbEngine;
pub struct CdbMemory;

/// Called once for every deal accepted by `cdb_solve`. The tricks are 20 numbers, null unless the status is `OK`.
pub type CdbSolved = unsafe extern "C" fn(context: *mut c_void, status: i32, tricks: *const u8, message: CdbText);

/// Declares exported functions that have no body yet. Replace an entry with a real function as you implement it, and remove the
/// macro with the last one.
macro_rules! not_implemented {
    ($(fn $name:ident($($argument:ident: $type:ty),* $(,)?);)+) => {
        $(
            #[allow(clippy::missing_safety_doc, clippy::too_many_arguments)]
            #[unsafe(no_mangle)]
            pub unsafe extern "C" fn $name($($argument: $type),*) -> i32 {
                $(let _ = $argument;)*
                NOT_IMPLEMENTED
            }
        )+
    };
}

#[unsafe(no_mangle)]
pub extern "C" fn cdb_abi_version() -> u32 {
    ABI_VERSION
}

not_implemented! {
    // Memory
    fn cdb_message(memory: *const CdbMemory, message: *mut CdbText);
    fn cdb_free_memory(memory: *mut CdbMemory);

    // Host
    fn cdb_open_host(workers: i32, table_mb: i32, maximum_table_mb: i32, large_table: u8, enabled: u8, host: *mut *mut CdbHost, memory: *mut *mut CdbMemory);
    fn cdb_close_host(host: *mut CdbHost);
    fn cdb_describe_auction(auction: *const CdbAuction, status: *mut CdbStatus, memory: *mut *mut CdbMemory);
    fn cdb_generate_deals(seed: CdbText, count: i32, deals: *mut CdbDeal, memory: *mut *mut CdbMemory);
    fn cdb_describe_hand(hand: u64, points: *mut i32, high_card_points: *mut i32, memory: *mut *mut CdbMemory);
    fn cdb_describe_pair(deal: *const CdbDeal, contract: *const CdbContract, points: *mut i32, trumps: *mut i32, memory: *mut *mut CdbMemory);
    fn cdb_score(contract: *const CdbContract, vulnerable: u8, score: *mut i32, memory: *mut *mut CdbMemory);

    // Double dummy
    fn cdb_describe_solver(host: *const CdbHost, bits: *mut i32, cores: *mut i32, version: *mut CdbText, platform: *mut CdbText, details: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_solve(host: *const CdbHost, deal: *const CdbDeal, context: *mut c_void, solved: CdbSolved, ticket: *mut u64, memory: *mut *mut CdbMemory);
    fn cdb_cancel(host: *const CdbHost, ticket: u64);
    fn cdb_analyse(host: *const CdbHost, tricks: *const u8, dealer: u8, vulnerability: u8, contract: *const CdbContract, contracts: *mut CdbContract, analysis: *mut CdbAnalysis, memory: *mut *mut CdbMemory);

    // System
    fn cdb_load_system(document: CdbText, system: *mut *mut CdbSystem, name: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_close_system(system: *mut CdbSystem);
    fn cdb_dump_system(system: *const CdbSystem, indented: u8, document: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_find_bid(system: *const CdbSystem, defence: u8, node_id: *const u8, node: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_has_convention(system: *const CdbSystem, name: CdbText, found: *mut u8, memory: *mut *mut CdbMemory);

    // Engine
    fn cdb_open_engine(host: *const CdbHost, system: *const CdbSystem, engine: *mut *mut CdbEngine, memory: *mut *mut CdbMemory);
    fn cdb_close_engine(engine: *mut CdbEngine);
    fn cdb_next_call(engine: *const CdbEngine, hand: u64, auction: *const CdbAuction, decision: *mut CdbDecision, memory: *mut *mut CdbMemory);
    fn cdb_bid_out(engine: *const CdbEngine, deal: *const CdbDeal, decisions: *mut CdbDecision, count: *mut i32, contract: *mut CdbContract, failure: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_explain(engine: *const CdbEngine, auction: *const CdbAuction, meaning: *mut CdbDecision, memory: *mut *mut CdbMemory);
    fn cdb_check(engine: *const CdbEngine, hand: u64, auction: *const CdbAuction, wrong: *mut u8, promised: *mut CdbText, suggested: *mut CdbDecision, memory: *mut *mut CdbMemory);
    fn cdb_deal_for_practice(engine: *const CdbEngine, practice: *const CdbPractice, found: *mut u8, deal: *mut CdbDeal, seat: *mut u8, memory: *mut *mut CdbMemory);

    // Editor
    fn cdb_generate_system(document: CdbText, rules: CdbText, system: *mut CdbText, conflicts: *mut CdbText, memory: *mut *mut CdbMemory);
    fn cdb_validate_system(document: CdbText, issues: *mut CdbText, memory: *mut *mut CdbMemory);
}
