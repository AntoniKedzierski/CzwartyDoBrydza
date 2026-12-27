import { playerPositions } from '@/api/models';
import { Waiting } from '@/components/Waiting';
import { BiddingBox } from '@/features/practice/components/BiddingBox';
import { Auction, Hand } from '@/ui';
import { nameOf, whole, type TableProps } from '../table';
import { DealHead } from './DealHead';
import { Frame } from './Frame';

/** The auction, held as in the practice modes, only that nobody is told what to bid. */
export function AuctionStage(props: TableProps) {
  const { trio, tell, busy } = props;
  const deal = trio.deal!;
  const waiting = deal.waiting == null ? null : deal.players[playerPositions.indexOf(deal.waiting)];
  const yourTurn = waiting !== null && whole(waiting) === whole(trio.you);

  return (
    <Frame {...props}>
      <section className="panel hand-panel">
        <DealHead trio={trio} deal={deal} />
        {deal.hand == null ? null : <Hand hand={deal.hand} />}
      </section>

      {deal.legal == null ? null : (
        <section className="panel box-panel">
          <h2>Twoja odzywka</h2>
          <BiddingBox legal={deal.legal} disabled={!yourTurn || busy} onBid={(bid) => tell('TrioBid', bid.type, bid.color, bid.value)} />
          {yourTurn || deal.error != null ? null : <Waiting>{waiting === null ? 'Liczę wynik' : `Licytuje ${nameOf(trio, waiting)}`}</Waiting>}
        </section>
      )}

      <section className="panel auction-panel">
        <h2>Licytacja</h2>
        <Auction key={deal.number} bidding={deal.bidding} dealer={deal.dealer} explain flagOffSystem={false} awaiting={deal.waiting} />
        {deal.error == null ? null : <p className="live-error">{deal.error}</p>}
      </section>
    </Frame>
  );
}
