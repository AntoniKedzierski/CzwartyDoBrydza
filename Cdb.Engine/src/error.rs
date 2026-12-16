use thiserror::Error;

#[derive(Debug, Error)]
pub enum EngineError {
    #[error("The bidding system is not valid JSON: {0}")]
    InvalidSystemJson(#[from] serde_json::Error),
}
