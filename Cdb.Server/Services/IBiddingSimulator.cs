using Model.Bidding.AI;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

public interface IBiddingSimulator {

    SimulationResponse Simulate(BiddingSystem system, SimulationRequest request);
}
