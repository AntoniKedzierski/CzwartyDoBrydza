namespace Cdb.Engine;

public enum EngineError {
    InvalidCard = 1,
    InvalidHand = 2,
    InvalidDeal = 3,
    InvalidCall = 4,
    InvalidAuction = 5,
    SolverUnavailable = 6,
    SolverFailed = 7,
    InvalidSystem = 8,
    BiddingFailed = 9,
    InvalidRequest = 10
}

/// <summary>The only exception the engine throws. The message is English and meant for logs, the code for the caller.</summary>
public sealed class EngineException : Exception {

    public EngineError Error { get; }


    public EngineException(EngineError error, string message, Exception? innerException = null) : base(message, innerException) {
        Error = error;
    }
}
