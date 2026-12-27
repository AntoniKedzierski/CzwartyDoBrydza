use thiserror::Error;

/// The numbers cross the C ABI.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(i32)]
pub enum ErrorKind {
    InvalidCard = 1,
    InvalidHand = 2,
    InvalidDeal = 3,
    InvalidCall = 4,
    InvalidAuction = 5,
    SolverUnavailable = 6,
    SolverFailed = 7,
    InvalidSystem = 8,
    BiddingFailed = 9,
    InvalidRequest = 10,
}

#[derive(Clone, Debug, PartialEq, Eq, Error)]
#[error("{message}")]
pub struct EngineError {
    pub kind: ErrorKind,
    pub message: String,
}

impl EngineError {
    pub fn new(kind: ErrorKind, message: impl Into<String>) -> Self {
        Self {
            kind,
            message: message.into(),
        }
    }
}
