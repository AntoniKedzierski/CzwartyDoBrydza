import { HubConnectionBuilder, HubConnectionState, LogLevel, type HubConnection } from '@microsoft/signalr';
import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { getTable, listTableInvitations } from '@/api/duo';
import { listFriends } from '@/api/friends';
import type { DuoInvitation, DuoSettings, DuoTableState, FriendsView, PracticeHint, TrioInvitation, TrioState } from '@/api/models';
import { toNumber } from '@/api/models';
import { getTrio, listTrioInvitations } from '@/api/trio';
import { appRoot } from '@/appRoot';
import { useAuth } from '@/auth/useAuth';
import type { DuoEnded, DuoNotice, TrioCommand, TrioEnded } from './contracts';
import { RealtimeContext, type ConnectionState, type RealtimeContextValue } from './realtimeContext';

/**
 * The single hub connection the whole application shares, opened as soon as somebody is signed in and closed when they are not.
 */
/*
 * Closing it is not merely tidiness: the server treats a closed connection as the person having left, which is exactly what
 * ends a two-player session. That is why there is one connection for the application rather than one per page - a page that
 * owned its own would end the session every time the user looked at something else.
 */
export function RealtimeProvider({ children }: { children: ReactNode }) {
  const { user } = useAuth();
  const hub = useRef<HubConnection | null>(null);

  // Starts as connecting rather than disconnected: with somebody signed in, a connection is always on its way up.
  const [connection, setConnection] = useState<ConnectionState>('connecting');
  const [friends, setFriends] = useState<FriendsView | null>(null);
  const [invitations, setInvitations] = useState<DuoInvitation[]>([]);
  const [table, setTable] = useState<DuoTableState | null>(null);
  const [ended, setEnded] = useState<DuoEnded | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [trioInvitations, setTrioInvitations] = useState<TrioInvitation[]>([]);
  const [trio, setTrio] = useState<TrioState | null>(null);
  const [trioEnded, setTrioEnded] = useState<{ message: string; last: TrioState } | null>(null);

  /** The same table outside of the state, for the event that ends it and has to keep what was last seen of it. */
  const lastTrio = useRef<TrioState | null>(null);

  const refreshFriends = useCallback(async () => {
    setFriends(await listFriends());
  }, []);

  useEffect(() => {
    if (user === null) {
      return;
    }

    let cancelled = false;
    const started = new HubConnectionBuilder()
      .withUrl(`${appRoot}/hubs/table`)
      // Never gives up: at a table for three the phones lie dark while the cards are played, and have to find their way back.
      .withAutomaticReconnect({ nextRetryDelayInMilliseconds: ({ previousRetryCount }) => [0, 2000, 5000][previousRetryCount] ?? 10000 })
      .configureLogging(LogLevel.Warning)
      .build();

    started.on('friendsChanged', () => { void refreshFriends(); });

    // Only one field of one entry changed, so the list is patched in place rather than fetched again.
    started.on('presenceChanged', (userId: string, presence: FriendsView['friends'][number]['presence']) => {
      setFriends((current) => current === null ? current : {
        ...current,
        friends: current.friends.map((friend) => (friend.userId === userId ? { ...friend, presence } : friend)),
      });
    });

    started.on('tableInvitation', (invitation: DuoInvitation) => {
      setInvitations((current) => [...current.filter((candidate) => candidate.id !== invitation.id), invitation]);
    });

    started.on('tableInvitationWithdrawn', (invitationId: string, message: string | null) => {
      setInvitations((current) => current.filter((candidate) => candidate.id !== invitationId));
      if (message !== null) {
        setNotice(message);
      }
    });

    started.on('table', (state: DuoTableState) => {
      setTable(state);
      setEnded(null);
      setNotice(null);
    });

    started.on('tableNotice', (received: DuoNotice) => { setNotice(received.message); });

    started.on('tableEnded', (received: DuoEnded) => {
      setTable(null);
      setNotice(null);
      setEnded(received);
    });

    const showTrio = (state: TrioState | null) => {
      lastTrio.current = state;
      setTrio(state);
    };

    // Two states sent at once may arrive in either order, and the older one must not win.
    const receiveTrio = (state: TrioState) => {
      const last = lastTrio.current;
      if (last?.sessionId !== state.sessionId || (toNumber(last.version) ?? 0) < (toNumber(state.version) ?? 0)) {
        showTrio(state);
        setTrioEnded(null);
      }
    };

    started.on('trio', receiveTrio);

    started.on('trioInvitation', (invitation: TrioInvitation) => {
      setTrioInvitations((current) => [...current.filter((candidate) => candidate.sessionId !== invitation.sessionId), invitation]);
    });

    started.on('trioInvitationWithdrawn', (invitationId: string) => {
      setTrioInvitations((current) => current.filter((candidate) => candidate.id !== invitationId));
    });

    started.on('trioNotice', (message: string) => { setNotice(message); });

    started.on('trioLeft', (sessionId: string) => {
      if (lastTrio.current?.sessionId === sessionId) {
        showTrio(null);
      }
    });

    started.on('trioEnded', (received: TrioEnded) => {
      const last = lastTrio.current;
      if (last?.sessionId === received.sessionId) {
        showTrio(null);
        setTrioEnded({ message: received.message, last });
      }
    });

    /** Whatever arrived while this page was not listening: before a reload, or while the connection was down. */
    const catchUp = () => Promise.all([
      refreshFriends(),
      listTableInvitations().then(setInvitations),
      getTable().then(setTable),
      listTrioInvitations().then(setTrioInvitations),
      getTrio().then((state) => (state === null ? showTrio(null) : receiveTrio(state))),
    ]);

    started.onreconnecting(() => { if (!cancelled) { setConnection('connecting'); } });
    started.onreconnected(() => {
      if (!cancelled) {
        setConnection('connected');
        catchUp().catch(() => undefined);
      }
    });
    started.onclose(() => { if (!cancelled) { setConnection('disconnected'); } });

    hub.current = started;

    started.start().then(
      async () => {
        if (cancelled) {
          return;
        }

        setConnection('connected');
        await catchUp();
      },
      () => { if (!cancelled) { setConnection('disconnected'); } },
    );

    // Signing out - or simply unmounting - takes the connection down with everything it was carrying, so none of it is left
    // behind for the next account to walk into.
    return () => {
      cancelled = true;
      hub.current = null;
      void started.stop();

      setConnection('connecting');
      setFriends(null);
      setInvitations([]);
      setTable(null);
      setNotice(null);
      setTrioInvitations([]);
      showTrio(null);
      setTrioEnded(null);
    };
  }, [user, refreshFriends]);

  /** Every hub call goes through here, so a call made while the connection is down fails with a readable message. */
  const invoke = useCallback(async <T,>(method: string, ...args: unknown[]): Promise<T> => {
    const current = hub.current;
    if (current === null || current.state !== HubConnectionState.Connected) {
      throw new Error('Brak połączenia z serwerem. Odczekaj chwilę i spróbuj ponownie.');
    }

    try {
      return await current.invoke<T>(method, ...args);
    } catch (reason) {
      // The client wraps a refusal in an English sentence of its own; what follows it was written for the user.
      const message = reason instanceof Error ? reason.message : String(reason);
      throw new Error(message.split('HubException: ').at(-1), { cause: reason });
    }
  }, []);

  /**
   * Answering an invitation takes it off the screen at once rather than waiting for the server to say so. The server sends the
   * same withdrawal anyway - this only spares the banner a round trip of sitting there after it has been dealt with. Putting it
   * back on a failure keeps an invitation that was never actually answered from vanishing.
   */
  const answer = useCallback(async (method: string, invitationId: string) => {
    let removed: DuoInvitation | undefined;

    setInvitations((current) => {
      removed = current.find((candidate) => candidate.id === invitationId);
      return current.filter((candidate) => candidate.id !== invitationId);
    });

    try {
      await invoke<void>(method, invitationId);
    } catch (reason) {
      if (removed !== undefined) {
        const restored = removed;
        setInvitations((current) => (current.some((candidate) => candidate.id === restored.id) ? current : [...current, restored]));
      }

      throw reason;
    }
  }, [invoke]);

  const value = useMemo<RealtimeContextValue>(() => ({
    connection,
    friends,
    refreshFriends,
    invitations,
    table,
    ended,
    clearEnded: () => setEnded(null),
    notice,
    inviteToTable: (friendUserId: string, settings: DuoSettings) => invoke<void>('InviteToTable', friendUserId, settings),
    acceptTableInvitation: (invitationId: string) => answer('AcceptTableInvitation', invitationId),
    declineTableInvitation: (invitationId: string) => answer('DeclineTableInvitation', invitationId),
    bid: (type: string, color: string, bidValue: number | null) => invoke<void>('Bid', type, color, bidValue),
    requestHint: () => invoke<PracticeHint>('Hint'),
    nextDeal: () => invoke<void>('NextDeal'),
    endTable: () => invoke<void>('EndTable'),
    trioInvitations,
    acceptTrioInvitation: (invitationId: string) => invoke<void>('AcceptTrioInvitation', invitationId),
    declineTrioInvitation: (invitationId: string) => invoke<void>('DeclineTrioInvitation', invitationId),
    trio,
    trioEnded,
    clearTrioEnded: () => setTrioEnded(null),
    tellTrio: (command: TrioCommand, ...args: unknown[]) => {
      setNotice(null);
      return invoke<void>(command, ...args);
    },
  }), [connection, friends, refreshFriends, invitations, table, ended, notice, trioInvitations, trio, trioEnded, invoke, answer]);

  return <RealtimeContext.Provider value={value}>{children}</RealtimeContext.Provider>;
}
