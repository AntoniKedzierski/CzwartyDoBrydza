import type { TrioState } from '@/api/models';
import { positionLabels } from '@/api/models';
import { Contract } from '@/ui';
import { signed, whole } from '../table';

/** The whole game so far: a row for every deal, a column for everybody, the bot included. */
export function Standings({ trio }: { trio: TrioState }) {
  if (trio.history.length === 0) {
    return null;
  }

  return (
    <section className="panel">
      <h2>Punkty w grze (IMP)</h2>
      <table className="trio-table">
        <thead>
          <tr>
            <th>Rozdanie</th>
            {trio.players.map((player) => <th key={player.userId ?? 'bot'}>{player.name}</th>)}
          </tr>
        </thead>
        <tbody>
          {trio.history.map((round) => (
            <tr key={round.number}>
              <th>
                {round.number}. <Contract contract={round.contract} />
                {round.contract.declarer == null ? null : ` ${positionLabels[round.contract.declarer]}`}
              </th>
              {round.points.map((points, player) => <td key={player}>{signed(whole(points))}</td>)}
            </tr>
          ))}
        </tbody>
        <tfoot>
          <tr>
            <th>Razem</th>
            {trio.players.map((player) => <td key={player.userId ?? 'bot'}>{signed(whole(player.points))}</td>)}
          </tr>
        </tfoot>
      </table>
    </section>
  );
}
