//! Bidding engine of Czwarty do brydża. The task is described in `AGENTS.md`.

pub mod bidding;
pub mod cards;
pub mod dds;
pub mod dealing;
pub mod engine;
pub mod error;
pub mod ffi;
pub mod scoring;
pub mod seats;
pub mod system;

pub use error::EngineError;
