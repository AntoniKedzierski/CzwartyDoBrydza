import { useState, type ReactNode } from 'react';
import { CloseIcon, RepeatIcon } from '@/components/icons';
import { ToolBar } from '@/components/ToolBar';
import { Waiting } from '@/components/Waiting';
import '@/features/practice/pages/PracticePage.css';
import { useRealtime } from '@/realtime/useRealtime';
import { Button, ConfirmDialog } from '@/ui';
import { isOver, type TableProps } from '../table';
import './trio.css';

interface FrameProps extends TableProps {
  /** The commands of this stage, before those that are always there. */
  commands?: ReactNode;
  children: ReactNode;
}

/** The view around every stage of the game: one bar, the column under it, and the two ways of undoing that need a question first. */
export function Frame({ trio, tell, busy, error, commands, children }: FrameProps) {
  const { connection } = useRealtime();
  const [asking, setAsking] = useState<'leave' | 'restart' | null>(null);

  const isHost = trio.players[Number(trio.you)].isHost;
  const inLobby = trio.phase === 'Lobby';
  const endsGame = inLobby ? isHost && trio.players.length > 1 : !isOver(trio);

  return (
    <div className="practice trio">
      <h1 className="sr-only">Gra w trójkę</h1>

      <ToolBar
        status={
          connection !== 'connected' ? <Waiting>Łączę z serwerem</Waiting> : trio.deal == null ? null : <>Rozdanie {trio.deal.number} z {trio.rounds}</>
        }
      >
        {commands}
        {!isHost || inLobby || trio.phase === 'Result' ? null : (
          <Button icon={RepeatIcon} disabled={busy} onClick={() => setAsking('restart')}>Od nowa</Button>
        )}
        <Button variant="danger" icon={CloseIcon} disabled={busy} onClick={() => (endsGame ? setAsking('leave') : tell('LeaveTrio'))}>Odejdź</Button>
      </ToolBar>

      <main className="practice-main">
        <div className="stack">
          {error === null ? null : <p className="live-error" role="alert">{error}</p>}
          {children}
        </div>
      </main>

      {asking !== 'leave' ? null : (
        <ConfirmDialog
          title="Odejść od stołu?"
          question={inLobby ? 'Stół zniknie także pozostałym.' : 'To kończy grę dla wszystkich. Punkty z rozegranych rozdań będzie jeszcze widać.'}
          cancelLabel="Zostań"
          confirmLabel="Odejdź"
          danger
          onConfirm={() => { setAsking(null); tell('LeaveTrio'); }}
          onClose={() => setAsking(null)}
        />
      )}

      {asking !== 'restart' ? null : (
        <ConfirmDialog
          title="Zacząć to rozdanie od nowa?"
          question="Wszyscy wracają do wpisywania kart, a licytacja przepada. Wpisane karty zostają do poprawienia."
          confirmLabel="Od nowa"
          confirmIcon={RepeatIcon}
          danger
          onConfirm={() => { setAsking(null); tell('RestartTrioDeal'); }}
          onClose={() => setAsking(null)}
        />
      )}
    </div>
  );
}
