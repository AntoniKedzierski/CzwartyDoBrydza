import { useCallback, useState } from 'react';
import { BackIcon, TableIcon } from '@/components/icons';
import '@/components/SetupCard.css';
import { useRealtime } from '@/realtime/useRealtime';
import type { TrioCommand } from '@/realtime/contracts';
import { Button, ComboBoxField } from '@/ui';
import { AuctionStage } from '../components/AuctionStage';
import { CardsStage } from '../components/CardsStage';
import { LobbyStage } from '../components/LobbyStage';
import { PlayStage } from '../components/PlayStage';
import { ResultStage } from '../components/ResultStage';
import { roundOptions } from '../components/rounds';
import { Standings } from '../components/Standings';
import '@/features/practice/pages/PracticePage.css';
import '../components/trio.css';

const stages = { Lobby: LobbyStage, Cards: CardsStage, Auction: AuctionStage, Play: PlayStage, Result: ResultStage } as const;

/**
 * Three people with real cards and a bot in the fourth seat. Like at the other tables everything lives on the server, so this
 * page renders what it was last sent and sends back what was pressed.
 */
export function TrioPage() {
  const { trio, trioEnded, clearTrioEnded, tellTrio, connection } = useRealtime();
  const [rounds, setRounds] = useState('6');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const tell = useCallback((command: TrioCommand, ...args: unknown[]) => {
    setBusy(true);
    setError(null);
    tellTrio(command, ...args)
      .catch((reason: unknown) => setError(reason instanceof Error ? reason.message : String(reason)))
      .finally(() => setBusy(false));
  }, [tellTrio]);

  if (trio !== null) {
    const Stage = stages[trio.phase];
    return <Stage trio={trio} tell={tell} busy={busy} error={error} />;
  }

  return (
    <div className="practice trio">
      <h1 className="sr-only">Gra w trójkę</h1>
      <main className="practice-main">
        {trioEnded !== null ? (
          <div className="stack">
            <section className="setup-card">
              <h2>Koniec gry</h2>
              <p>{trioEnded.message}</p>
              <Button variant="primary" className="trio-start" icon={BackIcon} onClick={clearTrioEnded}>Wróć</Button>
            </section>
            <Standings trio={trioEnded.last} />
          </div>
        ) : (
          <section className="setup-card">
            <h2>Gra w trójkę</h2>
            <p>
              Gracie prawdziwymi kartami, każdy ze swoim telefonem. Czwartym jest bot: licytuje, a do rozgrywki zawsze zostaje
              dziadkiem. Pary zmieniają się po każdym rozdaniu i każdy zbiera punkty na własne konto.
            </p>
            <ComboBoxField
              label="Liczba rozdań"
              hint="Po trzech rozdaniach każdy raz grał z botem, więc liczba jest wielokrotnością trzech."
              value={rounds}
              options={roundOptions}
              onChange={setRounds}
            />
            <Button variant="primary" className="trio-start" icon={TableIcon} disabled={busy || connection !== 'connected'} onClick={() => tell('CreateTrio', Number(rounds))}>Załóż stół</Button>
            {error === null ? null : <p className="live-error" role="alert">{error}</p>}
          </section>
        )}
      </main>
    </div>
  );
}
