import { playerPositions, positionLabels } from '@/api/models';
import { HelpTip } from '@/components/HelpTip';
import { ArrowRightIcon } from '@/components/icons';
import { Waiting } from '@/components/Waiting';
import { SaveDealButton } from '@/features/savedDeals/SaveDealButton';
import { DealAnalysis } from '@/features/simulation/components/DealAnalysis';
import { makesGame } from '@/features/simulation/sorting';
import { vulnerabilityLabels } from '@/features/simulation/vulnerability';
import { Button, DealCard } from '@/ui';
import { isOver, signed, whole, type TableProps } from '../table';
import { Frame } from './Frame';
import { Standings } from './Standings';
import { TricksForm } from './TricksForm';

/** What the deal was worth, who got what for it, and at last all the cards. */
export function ResultStage(props: TableProps) {
  const { trio, tell, busy } = props;
  const deal = trio.deal!;
  const result = deal.result!;
  const over = isOver(trio);
  const isHost = trio.players[whole(trio.you)].isHost;
  const isDeclarer = deal.play != null && whole(deal.play.players[playerPositions.indexOf(deal.play.declarer)]) === whole(trio.you);

  return (
    <Frame
      {...props}
      commands={over || !isHost ? null : <Button variant="primary" icon={ArrowRightIcon} disabled={busy} onClick={() => tell('NextTrioDeal')}>Następne rozdanie</Button>}
    >
      {over ? <Standings trio={trio} /> : null}

      <section className="panel trio-panel">
        <h2>{over ? 'Koniec gry · ostatnie rozdanie' : `Wynik rozdania ${deal.number}`}</h2>

        <dl className="trio-facts">
          <dt>Zapis</dt>
          <dd>{sideOf(whole(result.score))}{result.tricks == null ? '' : ` · lewy: ${result.tricks}`}</dd>
          <dt>W otwarte karty</dt>
          <dd>{sideOf(whole(result.solvedScore))}{result.solvedTricks == null ? '' : ` · lewy: ${result.solvedTricks}`}</dd>
          <dt>Par</dt>
          <dd>{sideOf(whole(result.parScore))}{result.parContracts.length === 0 ? '' : ` · ${result.parContracts.join(', ')}`}</dd>
        </dl>

        <table className="trio-table">
          <thead>
            <tr>
              <th>
                IMP
                <HelpTip>
                  Za licytację punktuje para, która razem licytowała: kontrakt rozegrany w otwarte karty porównuje się z parem. Za rozgrywkę
                  punktuje para, która razem grała: prawdziwy zapis porównuje się z rozgrywką w otwarte karty.
                </HelpTip>
              </th>
              <th>Licytacja</th>
              <th>Rozgrywka</th>
              <th>Razem</th>
            </tr>
          </thead>
          <tbody>
            {trio.players.map((player, index) => {
              const [auction, play] = [whole(result.points[index].auction), whole(result.points[index].play)];
              return (
                <tr key={player.userId ?? 'bot'}>
                  <th>{player.name}</th>
                  <td>{signed(auction)}</td>
                  <td>{signed(play)}</td>
                  <td>{signed(auction + play)}</td>
                </tr>
              );
            })}
          </tbody>
        </table>

        {!isDeclarer || deal.play == null ? null : (
          <TricksForm key={String(result.tricks)} play={deal.play} tricks={result.tricks == null ? null : whole(result.tricks)} tell={tell} busy={busy} />
        )}
        {over || isHost ? null : <Waiting>Czekam na następne rozdanie</Waiting>}
      </section>

      <DealCard
        title={`Rozdanie ${deal.number}`}
        meta={`Rozdaje ${positionLabels[deal.dealer]} · po partii ${vulnerabilityLabels[deal.vulnerability]}`}
        contract={result.deal.contract}
        declarer={result.deal.contract.declarer}
        game={makesGame(result.deal.contract)}
        hands={result.deal.hands}
        bidding={result.deal.bidding}
        dealer={deal.dealer}
        flagOffSystem={false}
        footnote={
          <>
            <SaveDealButton deal={result.deal} vulnerability={deal.vulnerability} />
            <DealAnalysis deal={result.deal} vulnerability={deal.vulnerability} />
          </>
        }
      />

      {over ? null : <Standings trio={trio} />}
    </Frame>
  );
}

/** A score is kept from north-south's point of view, and read as somebody's. */
function sideOf(score: number): string {
  return score === 0 ? '0' : `${Math.abs(score)} dla ${score > 0 ? 'NS' : 'EW'}`;
}
