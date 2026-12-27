//! Bidding engine of Czwarty do brydża. The task is described in `AGENTS.md`.

mod numbered;

pub mod bidding;
pub mod cards;
pub mod dds;
pub mod dealing;
pub mod editor;
pub mod engine;
pub mod error;
pub mod ffi;
pub mod host;
pub mod lead;
pub mod scoring;
pub mod seats;
pub mod system;

#[cfg(test)]
mod testing;

pub use error::{EngineError, ErrorKind};
