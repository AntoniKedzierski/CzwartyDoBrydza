//! Bidding engine of Czwarty do brydża. See `docs/model-reference.md` for the C# code it replaces.

pub mod bidding;
pub mod cards;
pub mod dds;
pub mod dealing;
pub mod engine;
pub mod error;
pub mod scoring;
pub mod seats;
pub mod system;

pub use error::EngineError;
