import { cardLabel, playerPositions, positionLabels } from '@/api/models';
import { SuitMark } from '@/components/suits';
import { Waiting } from '@/components/Waiting';
import { Auction, ContractChip, Hand } from '@/ui';
import { nameOf, whole, type TableProps } from '../table';
import { DealHead } from './DealHead';
import { Frame } from './Frame';
import { TricksForm } from './TricksForm';

/** The cards are played on a real table. This says who sits where, what the bot leads, and waits for the number of tricks. */
export function PlayStage(props: TableProps) {
  const { trio } = props;
  const deal = trio.deal!;
  const play = deal.play!;
  const declarer = play.players[playerPositions.indexOf(play.declarer)];
  const leader = play.players[playerPositions.indexOf(play.leader)];

  return (
    <Frame {...props}>
      <section className="panel trio-panel">
        <DealHead trio={trio} deal={deal} />
        <ContractChip contract={play.contract} declarer={play.declarer} />

        <ol className="trio-steps">
          {play.lead == null ? null : (
            <li>
              Bot wistuje: <strong>{cardLabel(play.lead).slice(0, -1)}<SuitMark suit={play.lead.color} /></strong>. Tę kartę trzeba zagrać.
            </li>
          )}
          {play.moved == null || play.movedTo == null ? null : (
            <li>
              <strong>{nameOf(trio, play.moved)}</strong> zamienia się miejscami z botem: siada na {positionLabels[play.movedTo]} i gra kartami
              bota, a swoje zostawia na {positionLabels[play.dummy]}.
            </li>
          )}
          <li><strong>{nameOf(trio, leader)}</strong> wistuje.</li>
          <li>Po wiście wyłóżcie karty z {positionLabels[play.dummy]}. To dziadek, zagrywa z niego <strong>{nameOf(trio, declarer)}</strong>.</li>
        </ol>
      </section>

      <section className="panel">
        <h2>Po rozgrywce</h2>
        {whole(declarer) === whole(trio.you) ? (
          <TricksForm play={play} tricks={null} tell={props.tell} busy={props.busy} />
        ) : (
          <Waiting>Liczbę lew wpisuje {nameOf(trio, declarer)}</Waiting>
        )}
      </section>

      {deal.hand == null ? null : (
        <section className="panel">
          <h2>Twoje karty</h2>
          <Hand hand={deal.hand} />
        </section>
      )}

      <section className="panel">
        <h2>Licytacja</h2>
        <Auction key={deal.number} bidding={deal.bidding} dealer={deal.dealer} explain flagOffSystem={false} awaiting={null} />
      </section>
    </Frame>
  );
}
