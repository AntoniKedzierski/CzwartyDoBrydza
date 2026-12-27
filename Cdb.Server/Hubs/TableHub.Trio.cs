using Microsoft.AspNetCore.SignalR;
using Cdb.Engine;
using Cdb.Server.Contracts;
using Cdb.Server.Services;

namespace Cdb.Server.Hubs;

/// <summary>The table for three people and a bot.</summary>
public partial class TableHub {

    public async Task CreateTrio(int rounds) {
        var userId = UserId();

        if (rounds is < 1 or > TrioSession.MaxRounds) {
            throw new HubException("Nieprawidłowa liczba rozdań.");
        }

        if (!_solver.IsAvailable) {
            throw new HubException("Analiza DDS jest niedostępna, a bez niej nie da się policzyć punktów.");
        }

        var name = await NameOf(userId);
        var session = IsSeated(userId) ? null : _trios.Create(userId, name, rounds);
        if (session == null) {
            throw new HubException("Siedzisz już przy stole. Odejdź od niego, zanim założysz nowy.");
        }

        await _trioNotifier.StateAsync(session);
        await _notifier.PresenceChangedAsync(userId);
    }


    public async Task InviteToTrio(Guid friendUserId) {
        var (session, userId) = SeatedAtTrio();

        if (userId != session.HostId || !session.InLobby) {
            throw new HubException("Zaprasza osoba, która założyła stół, zanim zacznie się gra.");
        }

        if (!await _friends.AreFriendsAsync(userId, friendUserId)) {
            throw new HubException("Możesz zaprosić tylko znajomego.");
        }

        if (_presence.PresenceOf(friendUserId) != FriendPresence.Online) {
            throw new HubException("Ten znajomy jest niedostępny.");
        }

        var invitation = _trios.Invite(session, await NameOf(userId), friendUserId, await NameOf(friendUserId));
        await _trioNotifier.InvitationAsync(invitation);
        await _trioNotifier.StateAsync(session);
    }


    public async Task AcceptTrioInvitation(Guid invitationId) {
        var userId = UserId();
        var invitation = _trios.TakeInvitation(invitationId, userId);

        if (invitation == null || invitation.ToUserId != userId) {
            throw new HubException("To zaproszenie już nie jest aktualne.");
        }

        await _trioNotifier.InvitationWithdrawnAsync(invitation);

        var refusal = IsSeated(userId) ? "Siedzisz już przy innym stole." : _trios.Join(invitation);
        if (refusal != null) {
            throw new HubException(refusal);
        }

        var (session, _) = SeatedAtTrio();
        if (session.Members.Count == TrioSession.People) {
            foreach (var late in _trios.InvitationsTo(session)) {
                _trios.TakeInvitation(late.Id, late.ToUserId);
                await _trioNotifier.InvitationWithdrawnAsync(late);
            }
        }

        await _trioNotifier.StateAsync(session);
        await _notifier.PresenceChangedAsync(userId);
    }


    /// <summary>The invited one declines, or the host takes the invitation back.</summary>
    public async Task DeclineTrioInvitation(Guid invitationId) {
        var userId = UserId();
        var invitation = _trios.TakeInvitation(invitationId, userId);

        if (invitation == null) {
            return;
        }

        await _trioNotifier.InvitationWithdrawnAsync(invitation, invitation.ToUserId == userId ? $"Zaproszenie odrzucone: {invitation.ToName}." : null);
        if (_trios.SessionOf(invitation.FromUserId) is TrioSession session) {
            await _trioNotifier.StateAsync(session);
        }
    }


    public Task SetTrioRounds(int rounds) => AtTrio((session, userId) => session.SetRounds(userId, rounds));


    public async Task ChooseTrioSystem(Guid systemId) {
        var operation = await _engines.GetAsync(systemId, UserId(), Context.User!.IsAdmin());
        if (operation.Result != SystemAccessResult.Success) {
            throw new HubException(EngineProvider.Explain(operation.Result));
        }

        await AtTrio((session, userId) => session.ChooseSystem(userId, systemId, operation.Value!));
    }


    public Task SetTrioReady(bool ready) => AtTrio((session, userId) => session.SetReady(userId, ready));


    /// <summary>The thirteen cards, two letters each: <c>AsKsTh</c>.</summary>
    public Task EnterTrioCards(string cards) {
        Hand hand;
        try {
            hand = new Hand(CardCodec.Decode(cards) ?? []);
        }
        catch (EngineException) {
            throw new HubException("Ręka musi mieć trzynaście różnych kart.");
        }

        return AtTrio((session, userId) => session.EnterCards(userId, hand));
    }


    public Task ReopenTrioCards() => AtTrio((session, userId) => session.ReopenCards(userId));


    public Task TrioBid(BidType type, BidColor color, int? value) {
        return AtTrio((session, userId) => session.Bid(userId, new PracticeStoredBid(type, color, value)), scores: true);
    }


    public Task EnterTrioTricks(int tricks) => AtTrio((session, userId) => session.EnterTricks(userId, tricks), scores: true);

    public Task RestartTrioDeal() => AtTrio((session, userId) => session.RestartDeal(userId));

    public Task NextTrioDeal() => AtTrio((session, userId) => session.NextDeal(userId));


    /// <summary>
    /// Leaves the table. In the middle of a game that ends it for everybody, and so does the host leaving the lobby. A guest only gives his place back,
    /// and once the game is over each of them leaves for himself.
    /// </summary>
    public async Task LeaveTrio() {
        var (session, userId) = SeatedAtTrio();

        if (session.IsOver || session.InLobby && userId != session.HostId) {
            _trios.Leave(session, userId);
            await _trioNotifier.LeftAsync(session, userId);
            await _trioNotifier.StateAsync(session);
            return;
        }

        await _trioNotifier.EndAsync(session, $"{await NameOf(userId)} odchodzi od stołu, więc gra jest zakończona.", userId);
    }


    /// <summary>A phone that wakes up gets the table as it is now.</summary>
    private async Task ReturnToTrio(Guid userId) {
        if (_trios.SessionOf(userId) is TrioSession session) {
            _presence.SetBusy(userId, true);
            await _trioNotifier.StateAsync(session);
        }
    }


    private (TrioSession Session, Guid UserId) SeatedAtTrio() {
        var userId = UserId();
        return (_trios.SessionOf(userId) ?? throw new HubException("Nie siedzisz przy żadnym stole."), userId);
    }


    private async Task AtTrio(Func<TrioSession, Guid, string?> command, bool scores = false) {
        var (session, userId) = SeatedAtTrio();

        if (command(session, userId) is string refusal) {
            throw new HubException(refusal);
        }

        await _trioNotifier.StateAsync(session);
        if (!scores) {
            return;
        }

        try {
            await session.ScoreAsync(_solver);
        }
        catch (EngineException) {
            throw new HubException("Nie udało się przeanalizować rozdania. Wpisz wynik jeszcze raz.");
        }

        await _trioNotifier.StateAsync(session);
    }
}
