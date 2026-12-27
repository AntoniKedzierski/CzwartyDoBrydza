//! The slice of the C interface of DDS that is used here. Sizes, numbers and traps are in `docs/dds.md`.

use std::ffi::{CStr, c_char, c_void};
use std::ptr::NonNull;
use std::sync::{Mutex, PoisonError};

const NO_FAULT: i32 = 1;

/// Hand, then suit from spades to clubs. The bit number is the rank, so the two is bit 2 and the ace bit 14.
pub type Holdings = [[u32; 4]; 4];

/// Denomination from spades to clubs and then no trump, then hand.
pub type Tricks = [[i32; 4]; 5];

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct ParContract {
    pub under_tricks: i32,
    pub over_tricks: i32,
    pub level: i32,
    /// No trump, then from spades to clubs.
    pub denomination: i32,
    /// A hand, or 4 north-south and 5 east-west.
    pub seats: i32,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct Par {
    pub score: i32,
    pub count: i32,
    pub contracts: [ParContract; 10],
}

#[repr(C)]
pub struct Info {
    pub major: i32,
    pub minor: i32,
    pub patch: i32,
    pub version: [c_char; 10],
    pub system: i32,
    pub bits: i32,
    pub compiler: i32,
    pub constructor: i32,
    pub cores: i32,
    pub threading: i32,
    pub threads: i32,
    pub thread_sizes: [c_char; 128],
    pub details: [c_char; 1024],
}

const _: () = assert!(size_of::<Info>() == 1204);

unsafe extern "C" {
    fn dds_c_create_solvercontext(table_kind: i32, default_mb: i32, maximum_mb: i32) -> *mut c_void;
    fn dds_c_destroy_solvercontext(context: *mut c_void);
    fn dds_c_calc_dd_table(context: *mut c_void, deal: *const Holdings, results: *mut Tricks) -> i32;
    fn DealerParBin(table: *const Tricks, par: *mut Par, dealer: i32, vulnerable: i32) -> i32;
    fn GetDDSInfo(info: *mut Info);
    fn ErrorMessage(code: i32, line: *mut c_char);
}

/// The older functions make no promise about being called from two threads at once.
static OLDER_FUNCTIONS: Mutex<()> = Mutex::new(());

/// A solver with a transposition table of its own.
pub struct Context(NonNull<c_void>);

// SAFETY: a context is not tied to the thread that made it, it only must not be used by two at a time. `solve` takes it by `&mut`.
unsafe impl Send for Context {}

impl Context {
    pub fn new(large_table: bool, default_mb: i32, maximum_mb: i32) -> Option<Context> {
        // SAFETY: only numbers go in, and a failure comes back as null.
        NonNull::new(unsafe { dds_c_create_solvercontext(large_table.into(), default_mb, maximum_mb) }).map(Context)
    }

    pub fn solve(&mut self, deal: &Holdings) -> Result<Tricks, String> {
        let mut tricks = Tricks::default();
        // SAFETY: the context is alive and ours alone, and both arrays have the layout DDS declares.
        let code = unsafe { dds_c_calc_dd_table(self.0.as_ptr(), deal, &mut tricks) };
        checked(code, tricks)
    }
}

impl Drop for Context {
    fn drop(&mut self) {
        // SAFETY: the context came from the matching function and nobody else has it.
        unsafe { dds_c_destroy_solvercontext(self.0.as_ptr()) }
    }
}

pub fn par(table: &Tricks, dealer: i32, vulnerable: i32) -> Result<Par, String> {
    let mut par = Par::default();
    let code = {
        let _guard = OLDER_FUNCTIONS.lock().unwrap_or_else(PoisonError::into_inner);
        // SAFETY: both structs have the layout DDS declares.
        unsafe { DealerParBin(table, &mut par, dealer, vulnerable) }
    };
    checked(code, par)
}

pub fn info() -> Info {
    let _guard = OLDER_FUNCTIONS.lock().unwrap_or_else(PoisonError::into_inner);
    // SAFETY: a struct of numbers and characters may be all zeros, and DDS fills it in.
    unsafe {
        let mut info = std::mem::zeroed();
        GetDDSInfo(&mut info);
        info
    }
}

/// The text up to its closing zero, or all of it when there is none.
pub fn text(characters: &[c_char]) -> String {
    let bytes: Vec<u8> = characters.iter().map(|&character| character as u8).collect();
    let text = CStr::from_bytes_until_nul(&bytes).map_or(&bytes[..], CStr::to_bytes);
    String::from_utf8_lossy(text).into_owned()
}

fn checked<T>(code: i32, answer: T) -> Result<T, String> {
    if code == NO_FAULT {
        return Ok(answer);
    }

    let mut line = [0; 80];
    // SAFETY: the buffer has the eighty characters DDS asks for.
    unsafe { ErrorMessage(code, line.as_mut_ptr()) };
    Err(format!("DDS returned error {code}: {}", text(&line)))
}
