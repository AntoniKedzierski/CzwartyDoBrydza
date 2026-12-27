using Microsoft.AspNetCore.SignalR;
using Cdb.Server.Contracts;
using Cdb.Server.Hubs;

namespace Cdb.Server.Services;

/// <summary>What the server tells the clients about the tables for three.</summary>
public interface ITrioNotifier {

    /// <summary>Sends everybody at the table his own view of it.</summary>
    Task StateAsync(TrioSession session);

    /// <summary>The table as one account may see it, null when it does not sit there.</summary>
    TrioState? StateFor(TrioSession session, Guid userId);

    Task InvitationAsync(TrioInvitation invitation);

    /// <summary>Takes an invitation off the screen of the invited one, and passes a remark on to whoever sent it.</summary>
    Task InvitationWithdrawnAsync(TrioInvitation invitation, string? message = null);

    /// <summary>Clears the table from every screen of the one who has left it.</summary>
    Task LeftAsync(TrioSession session, Guid userId);

    /// <summary>Breaks the table up, and tells everybody but the one who left why.</summary>
    Task EndAsync(TrioSession session, string message, Guid leaver);
}


public class TrioNotifier : ITrioNotifier {

    private readonly IHubContext<TableHub> _hub;
    private readonly IPresenceTracker _presence;
    private readonly ITrioService _trios;
    private readonly ITableNotifier _tables;


    public TrioNotifier(IHubContext<TableHub> hub, IPresenceTracker presence, ITrioService trios, ITableNotifier tables) {
        _hub = hub;
        _presence = presence;
        _trios = trios;
        _tables = tables;
    }


    public Task StateAsync(TrioSession session) {
        // Somebody may have left a finished game while the others still look at the score.
        var present = session.Members.Where(member => _trios.SessionOf(member) == session);
        return Task.WhenAll(present.Select(member => To(member).SendAsync("trio", StateFor(session, member))));
    }


    public TrioState? StateFor(TrioSession session, Guid userId) {
        return session.StateFor(userId, _trios.InvitationsTo(session), member => _trios.SessionOf(member) == session && _presence.PresenceOf(member) != FriendPresence.Offline);
    }


    public Task InvitationAsync(TrioInvitation invitation) {
        return To(invitation.ToUserId).SendAsync("trioInvitation", invitation);
    }


    public async Task InvitationWithdrawnAsync(TrioInvitation invitation, string? message = null) {
        await To(invitation.ToUserId).SendAsync("trioInvitationWithdrawn", invitation.Id);

        if (message != null) {
            await To(invitation.FromUserId).SendAsync("trioNotice", message);
        }
    }


    public async Task LeftAsync(TrioSession session, Guid userId) {
        await To(userId).SendAsync("trioLeft", session.Id);
        await _tables.PresenceChangedAsync(userId);
    }


    public async Task EndAsync(TrioSession session, string message, Guid leaver) {
        var (members, invitations) = (session.Members, _trios.InvitationsTo(session));
        if (!_trios.End(session)) {
            return;
        }

        var ended = new TrioEnded(session.Id, message);
        await Task.WhenAll(members.Where(member => member != leaver).Select(member => To(member).SendAsync("trioEnded", ended)));
        await Task.WhenAll(invitations.Select(invitation => InvitationWithdrawnAsync(invitation)));
        await Task.WhenAll(members.Where(member => member != leaver).Select(_tables.PresenceChangedAsync));
        await LeftAsync(session, leaver);
    }


    private IClientProxy To(Guid userId) => _hub.Clients.Clients(_presence.ConnectionsOf(userId));
}
