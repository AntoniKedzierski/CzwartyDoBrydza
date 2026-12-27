using System.Collections.Concurrent;
using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

public interface ITrioService {

    /// <summary>Null when the account already sits at such a table.</summary>
    TrioSession? Create(Guid hostId, string hostName, int rounds);

    TrioSession? SessionOf(Guid userId);

    /// <summary>Replaces an earlier invitation of the same person to the same table.</summary>
    TrioInvitation Invite(TrioSession session, string fromName, Guid toId, string toName);

    /// <summary>Only the two accounts it names may take an invitation off the board.</summary>
    TrioInvitation? TakeInvitation(Guid invitationId, Guid userId);

    IReadOnlyList<TrioInvitation> InvitationsFor(Guid userId);

    IReadOnlyList<TrioInvitation> InvitationsTo(TrioSession session);

    /// <summary>Seats an invited account. The answer is null when it worked, and otherwise why it did not.</summary>
    string? Join(TrioInvitation invitation);

    /// <summary>Frees one place, and forgets the table with the last one.</summary>
    void Leave(TrioSession session, Guid userId);

    /// <summary>Breaks the table up. False when somebody else already has.</summary>
    bool End(TrioSession session);
}


/// <summary>
/// The tables for three, in memory like the others. A lost connection does not end one: phones go dark while the cards are played. A table goes
/// when somebody leaves it, or when nobody has been at it for hours.
/// </summary>
public class TrioService : ITrioService {

    private static readonly TimeSpan Forgotten = TimeSpan.FromHours(6);

    private readonly ConcurrentDictionary<Guid, TrioSession> _sessions = new();
    private readonly ConcurrentDictionary<Guid, Guid> _seated = new();
    private readonly ConcurrentDictionary<Guid, TrioInvitation> _invitations = new();

    private readonly IPresenceTracker _presence;
    private readonly IEngineHost _host;


    public TrioService(IPresenceTracker presence, IEngineHost host) {
        _presence = presence;
        _host = host;
    }


    public TrioSession? Create(Guid hostId, string hostName, int rounds) {
        foreach (var stale in _sessions.Values.Where(IsForgotten)) {
            End(stale);
        }

        var session = new TrioSession(_host, hostId, hostName, rounds);
        if (!_seated.TryAdd(hostId, session.Id)) {
            return null;
        }

        _sessions[session.Id] = session;
        _presence.SetBusy(hostId, true);
        return session;
    }


    public TrioSession? SessionOf(Guid userId) {
        return _seated.TryGetValue(userId, out var sessionId) ? _sessions.GetValueOrDefault(sessionId) : null;
    }


    public TrioInvitation Invite(TrioSession session, string fromName, Guid toId, string toName) {
        foreach (var stale in InvitationsTo(session).Where(invitation => invitation.ToUserId == toId)) {
            _invitations.TryRemove(stale.Id, out _);
        }

        var invitation = new TrioInvitation(Guid.NewGuid(), session.Id, session.HostId, fromName, toId, toName, session.Rounds);
        _invitations[invitation.Id] = invitation;
        return invitation;
    }


    public TrioInvitation? TakeInvitation(Guid invitationId, Guid userId) {
        var found = _invitations.TryGetValue(invitationId, out var invitation) && (invitation.FromUserId == userId || invitation.ToUserId == userId);
        return found && _invitations.TryRemove(invitationId, out var taken) ? taken : null;
    }


    public IReadOnlyList<TrioInvitation> InvitationsFor(Guid userId) {
        return [.. _invitations.Values.Where(invitation => invitation.ToUserId == userId)];
    }


    public IReadOnlyList<TrioInvitation> InvitationsTo(TrioSession session) {
        return [.. _invitations.Values.Where(invitation => invitation.SessionId == session.Id)];
    }


    public string? Join(TrioInvitation invitation) {
        if (!_sessions.TryGetValue(invitation.SessionId, out var session)) {
            return "Tego stołu już nie ma.";
        }

        if (!_seated.TryAdd(invitation.ToUserId, session.Id)) {
            return "Siedzisz już przy innym stole.";
        }

        var refusal = session.Join(invitation.ToUserId, invitation.ToName);
        if (refusal == null) {
            _presence.SetBusy(invitation.ToUserId, true);
        }
        else {
            _seated.TryRemove(invitation.ToUserId, out _);
        }

        return refusal;
    }


    public void Leave(TrioSession session, Guid userId) {
        session.LeaveLobby(userId);

        if (_seated.TryRemove(new KeyValuePair<Guid, Guid>(userId, session.Id))) {
            _presence.SetBusy(userId, false);
        }

        if (!_seated.Values.Contains(session.Id)) {
            _sessions.TryRemove(session.Id, out _);
        }
    }


    public bool End(TrioSession session) {
        if (!_sessions.TryRemove(session.Id, out _)) {
            return false;
        }

        foreach (var member in session.Members) {
            Leave(session, member);
        }

        foreach (var invitation in InvitationsTo(session)) {
            _invitations.TryRemove(invitation.Id, out _);
        }

        return true;
    }


    private bool IsForgotten(TrioSession session) {
        return DateTimeOffset.UtcNow - session.LastUsed > Forgotten && session.Members.All(member => _presence.PresenceOf(member) == FriendPresence.Offline);
    }
}
