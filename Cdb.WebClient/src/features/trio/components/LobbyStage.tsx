import { useEffect, useState } from 'react';
import { listBiddingSystems } from '@/api/biddingSystems';
import type { BiddingSystemSummary, TrioPlayer } from '@/api/models';
import { CheckIcon, CloseIcon, PencilIcon, UsersIcon } from '@/components/icons';
import { SystemPicker } from '@/components/SystemPicker';
import { useRealtime } from '@/realtime/useRealtime';
import { Button, ComboBoxField, Field } from '@/ui';
import { whole, type TableProps } from '../table';
import { Frame } from './Frame';
import { roundOptions } from './rounds';

/** Before the game: who plays, for how long, and what everybody's bot is to bid with. */
export function LobbyStage(props: TableProps) {
  const { trio, tell, busy } = props;
  const { friends, declineTrioInvitation } = useRealtime();
  const [systems, setSystems] = useState<BiddingSystemSummary[]>([]);
  const [friendId, setFriendId] = useState('');

  useEffect(() => {
    let cancelled = false;
    listBiddingSystems().then((loaded) => { if (!cancelled) { setSystems(loaded); } }, () => undefined);
    return () => { cancelled = true; };
  }, []);

  const you = trio.players[whole(trio.you)];
  const free = 3 - trio.players.length;
  const available = (friends?.friends ?? []).filter((friend) => friend.presence === 'Online' && trio.invited.every((invitation) => invitation.toUserId !== friend.userId));
  const chosen = available.some((friend) => friend.userId === friendId) ? friendId : '';

  return (
    <Frame
      {...props}
      commands={you.ready ? (
        <Button icon={PencilIcon} disabled={busy} onClick={() => tell('SetTrioReady', false)}>Jeszcze nie</Button>
      ) : (
        <Button variant="primary" icon={CheckIcon} disabled={busy || you.systemId == null} onClick={() => tell('SetTrioReady', true)}>Zaczynamy</Button>
      )}
    >
      <section className="panel trio-panel">
        <h2>Gracze</h2>
        <ul className="trio-people">
          {trio.players.map((player) => (
            <li key={player.userId}>
              <span className="trio-name">{player.name}</span>
              <span className="trio-role">{stateOf(player)}</span>
            </li>
          ))}
          {trio.invited.map((invitation) => (
            <li key={invitation.id}>
              <span className="trio-name">{invitation.toName}</span>
              <span className="trio-role">zaproszenie wysłane</span>
              {!you.isHost ? null : (
                <Button icon={CloseIcon} onClick={() => { declineTrioInvitation(invitation.id).catch(() => undefined); }}>Cofnij</Button>
              )}
            </li>
          ))}
          {free <= trio.invited.length ? null : <li><span className="trio-role">Wolne miejsca: {free - trio.invited.length}</span></li>}
        </ul>

        {!you.isHost || free === 0 ? null : (
          <div className="trio-form">
            <ComboBoxField
              label="Znajomy"
              hint="Widać tu tylko znajomych, którzy są online i nie siedzą przy innym stole."
              value={chosen}
              options={available.map((friend) => ({ value: friend.userId, label: friend.displayName ?? friend.username }))}
              onChange={setFriendId}
              placeholder={available.length === 0 ? 'Nikt nie jest teraz dostępny' : 'Wybierz'}
              disabled={available.length === 0}
            />
            <Button icon={UsersIcon} disabled={busy || chosen === ''} onClick={() => tell('InviteToTrio', chosen)}>Zaproś</Button>
          </div>
        )}
      </section>

      <section className="panel trio-panel">
        <h2>Ustawienia</h2>
        <Field label="System twojego bota" hint="Tym systemem bot licytuje w rozdaniach, w których gra z tobą w parze. Pozostali widzą, co znaczą jego odzywki.">
          <SystemPicker systems={systems} systemId={you.systemId ?? ''} disabled={busy} placeholder="Wybierz" onSystemId={(id) => tell('ChooseTrioSystem', id)} />
        </Field>

        {you.isHost ? (
          <ComboBoxField
            label="Liczba rozdań"
            hint="Po trzech rozdaniach każdy raz grał z botem, więc liczba jest wielokrotnością trzech."
            value={String(trio.rounds)}
            options={roundOptions}
            onChange={(rounds) => tell('SetTrioRounds', Number(rounds))}
            disabled={busy}
          />
        ) : (
          <p className="trio-text">Liczba rozdań: {trio.rounds}</p>
        )}
      </section>
    </Frame>
  );
}

function stateOf(player: TrioPlayer): string {
  if (!player.connected) {
    return 'brak połączenia';
  }

  return player.systemName == null ? 'wybiera system' : `${player.systemName} · ${player.ready ? 'można zaczynać' : 'jeszcze chwila'}`;
}
