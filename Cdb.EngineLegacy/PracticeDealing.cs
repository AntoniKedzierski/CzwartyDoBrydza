using Model.Bidding.Bids;
using Model.Dealing;
using Model.Helpers;
using Domain = Model.Enums;

namespace Cdb.Engine;

internal static class PracticeDealing {

    public static PracticeDeal? Deal(LoadedSystem system, PracticeRequest request) {
        if (request.Seats.Count == 0) {
            throw Invalid("Nobody is practising.");
        }

        if (request.OpeningId != null && request.DefenceId != null) {
            throw Invalid("An opening and a defence cannot be practised in one deal.");
        }

        var opening = Find(request.OpeningId, system.Tree.FindOpening, "opening");
        var defence = Find(request.DefenceId, system.Tree.FindDefence, "defence");
        var random = DealRandom.ForDeal(request.Seed, request.Index);

        // Drawn before the cards and only when there is a choice, or a seed would stop giving the deals it gave so far.
        var seat = (Domain.PlayerPosition)(request.Seats.Count == 1 ? request.Seats[0] : request.Seats[random.Next(request.Seats.Count)]);

        if (!string.IsNullOrWhiteSpace(request.Convention) || defence != null) {
            var found = ConventionDealer.Find(system.Tree, Targets(system, request.Convention, defence), opening, defence, (Domain.PracticeRole)request.Role, random, seat);
            return found == null ? null : new PracticeDeal(found.Hands.ToContract(found.Dealer), (PlayerPosition)seat);
        }

        var bidder = request.Role == PracticeRole.Responder ? seat.GetPartner() : seat;
        var hands = PracticeDealer.Deal(random, opening, bidder);
        return hands == null ? null : new PracticeDeal(hands.ToContract((Domain.PlayerPosition)Board.DealerOf(request.Index)), (PlayerPosition)seat);
    }


    /// <summary>The bids looked for: those of the convention, or the defence itself when it is practised alone.</summary>
    private static HashSet<BidNode> Targets(LoadedSystem system, string? convention, BidNode? defence) {
        if (string.IsNullOrWhiteSpace(convention)) {
            return new HashSet<BidNode>(ReferenceEqualityComparer.Instance) { defence! };
        }

        var targets = system.BidsOf(convention);
        return targets.Count > 0 ? targets : throw Invalid($"The system has no convention '{convention}'.");
    }


    private static BidNode? Find(Guid? nodeId, Func<Guid?, BidNode?> find, string kind) {
        return nodeId == null ? null : find(nodeId) ?? throw Invalid($"The system has no {kind} {nodeId}.");
    }


    private static EngineException Invalid(string message) => new(EngineError.InvalidRequest, message);
}
