using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

public interface IBiddingSimulator {

    SimulationResponse Simulate(IBiddingEngine engine, SimulationRequest request);
}
