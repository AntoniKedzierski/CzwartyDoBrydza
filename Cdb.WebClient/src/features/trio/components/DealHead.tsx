import type { TrioDeal, TrioState } from '@/api/models';
import { playerPositions, positionLabels } from '@/api/models';
import { vulnerabilityLabels } from '@/features/simulation/vulnerability';
import { nameOf, whole } from '../table';

/** Which deal it is and who sits where. During the play the seats are those people have moved to. */
export function DealHead({ trio, deal }: { trio: TrioState; deal: TrioDeal }) {
  const { play } = deal;
  const players = play?.players ?? deal.players;

  const role = (seat: (typeof playerPositions)[number]) => {
    if (play == null) {
      return seat === deal.dealer ? 'rozdaje' : '';
    }

    return seat === play.declarer ? 'rozgrywa' : seat === play.dummy ? 'dziadek' : seat === play.leader ? 'wistuje' : '';
  };

  return (
    <>
      <div className="panel-head">
        <h2 className="deal-title">Rozdanie {deal.number}</h2>
        <span className="deal-meta">
          Rozdaje {positionLabels[deal.dealer]} · po partii {vulnerabilityLabels[deal.vulnerability]}
        </span>
      </div>

      <ul className="trio-seats">
        {playerPositions.map((seat, index) => (
          <li key={seat} className={whole(players[index]) === whole(trio.you) ? 'you' : undefined}>
            <span className="trio-seat">{positionLabels[seat]}</span>
            <span className="trio-name">{nameOf(trio, players[index])}</span>
            <span className="trio-role">{role(seat)}</span>
          </li>
        ))}
      </ul>
    </>
  );
}
