using Model.Bidding.Bids;
using Domain = Model.Enums;

namespace Cdb.Engine;

/// <summary>Between the types of the contract and those of Model. The enums share their numbers, so they are simply cast.</summary>
internal static class ModelMapping {

    public static Model.Hand ToModel(this Hand hand) {
        if (hand == default) {
            throw new EngineException(EngineError.InvalidHand, "The hand is empty.");
        }

        return new Model.Hand(hand.Cards.Select(card => new Model.Card((Domain.CardValue)card.Value, (Domain.CardColor)card.Color)));
    }


    public static Hand ToContract(this Model.Hand hand) {
        return new Hand(hand.Cards.Select(card => new Card((CardValue)card.Value, (CardColor)card.Color)));
    }


    public static Dictionary<Domain.PlayerPosition, Model.Hand> ToModel(this Deal deal) {
        return Enum.GetValues<PlayerPosition>().ToDictionary(seat => (Domain.PlayerPosition)seat, seat => deal[seat].ToModel());
    }


    public static Deal ToContract(this IReadOnlyDictionary<Domain.PlayerPosition, Model.Hand> hands, Domain.PlayerPosition dealer) {
        return new Deal(
            (PlayerPosition)dealer,
            hands[Domain.PlayerPosition.North].ToContract(),
            hands[Domain.PlayerPosition.East].ToContract(),
            hands[Domain.PlayerPosition.South].ToContract(),
            hands[Domain.PlayerPosition.West].ToContract());
    }


    public static Bid ToModel(this Call call) {
        return new Bid { Type = (Domain.BidType)call.Type, Color = (Domain.BidColor)call.Color, Value = call.Level };
    }


    public static Call ToContract(this Bid bid) {
        return new Call((BidType)bid.Type, (BidColor)bid.Color, bid.Value);
    }


    public static CallDecision ToDecision(this Bid bid) {
        // The engine answers a system bid with the node of the tree itself. A natural bid is a node made up on the spot.
        var node = bid is BidNode { IsFromSystem: true } systemNode ? systemNode : null;
        var convention = string.IsNullOrWhiteSpace(node?.Convention) ? null : node.Convention;

        return new CallDecision(bid.ToContract(), node?.NodeId, convention, bid.Explanation);
    }


    public static SystemBid ToSystemBid(this BidNode node) {
        return new SystemBid(node.NodeId, node.ToContract(), node.Condition, node.Convention, node.Description, [.. node.Interjections.Select(ToContract)]);
    }


    public static Contract? ToContract(this Model.Bidding.Contract contract) {
        return contract.Passed
            ? null
            : new Contract((PlayerPosition)contract.Player, contract.Value, (BidColor)contract.Color, contract.IsDoubled, contract.IsRedoubled);
    }


    public static Model.Bidding.Contract ToModel(this Contract contract) {
        return new Model.Bidding.Contract {
            Player = (Domain.PlayerPosition)contract.Declarer,
            Value = contract.Level,
            Color = (Domain.BidColor)contract.Color,
            IsDoubled = contract.IsDoubled,
            IsRedoubled = contract.IsRedoubled
        };
    }


    /// <summary>Plays the calls into a fresh auction, which refuses an illegal one and anything after the end.</summary>
    public static Model.Bidding.Auction ToModel(this Auction auction) {
        ArgumentNullException.ThrowIfNull(auction);

        var result = new Model.Bidding.Auction();
        result.Start((Domain.PlayerPosition)auction.Dealer);

        for (var index = 0; index < auction.Calls.Count; index++) {
            try {
                result.Submit(auction.Calls[index].ToModel());
            }
            catch (InvalidOperationException exception) {
                throw new EngineException(EngineError.InvalidAuction, $"Call {index + 1} of the auction, {auction.Calls[index]}, cannot be made: {exception.Message}", exception);
            }
        }

        return result;
    }


    public static Auction ToContract(this Model.Bidding.Auction auction) {
        return new Auction((PlayerPosition)auction.Dealer, auction.AuctionHistory.Select(ToContract));
    }
}
