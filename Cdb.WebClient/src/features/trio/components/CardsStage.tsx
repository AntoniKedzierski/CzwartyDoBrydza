import { useState } from 'react';
import type { CardColor, CardValue, SimulationCard } from '@/api/models';
import { cardColors, cardLabel, cardValues } from '@/api/models';
import { BroomIcon, CheckIcon, PencilIcon } from '@/components/icons';
import { SuitMark } from '@/components/suits';
import { Waiting } from '@/components/Waiting';
import { Button, Hand } from '@/ui';
import { whole, type TableProps } from '../table';
import { DealHead } from './DealHead';
import { Frame } from './Frame';
import { Standings } from './Standings';

const suits: readonly CardColor[] = [...cardColors].reverse();
const ranks: readonly CardValue[] = [...cardValues].reverse();

/** How the hub writes a card: `As`, `Th`. */
function codeOf(value: CardValue, color: CardColor): string {
  return `${'23456789TJQKA'[cardValues.indexOf(value)]}${'cdhs'[cardColors.indexOf(color)]}`;
}

/** Everybody copies the cards he was dealt. The bot has those that nobody entered. */
export function CardsStage(props: TableProps) {
  const { trio, tell, busy } = props;
  const deal = trio.deal!;

  if (!trio.players[whole(trio.you)].ready) {
    return <CardEntry key={`${trio.sessionId}/${deal.number}`} {...props} entered={deal.hand?.cards ?? []} />;
  }

  const missing = trio.players.filter((player) => !player.ready).map((player) => player.name);

  return (
    <Frame {...props} commands={<Button icon={PencilIcon} disabled={busy} onClick={() => tell('ReopenTrioCards')}>Popraw karty</Button>}>
      <section className="panel">
        <DealHead trio={trio} deal={deal} />
        {deal.hand == null ? null : <Hand hand={deal.hand} />}
        <Waiting>Karty wpisują jeszcze: {missing.join(', ')}</Waiting>
      </section>
      <Standings trio={trio} />
    </Frame>
  );
}

function CardEntry({ entered, ...props }: TableProps & { entered: readonly SimulationCard[] }) {
  const { trio, tell, busy } = props;
  const deal = trio.deal!;
  const [cards, setCards] = useState<ReadonlySet<string>>(() => new Set(entered.map((card) => codeOf(card.value, card.color))));

  const toggle = (code: string) => {
    setCards((current) => {
      const next = new Set(current);
      if (!next.delete(code)) {
        next.add(code);
      }

      return next;
    });
  };

  return (
    <Frame
      {...props}
      commands={
        <>
          <Button variant="primary" icon={CheckIcon} disabled={busy || cards.size !== 13} onClick={() => tell('EnterTrioCards', [...cards].join(''))}>Gotowe</Button>
          <Button icon={BroomIcon} disabled={cards.size === 0} onClick={() => setCards(new Set())}>Wyczyść</Button>
        </>
      }
    >
      <section className="panel">
        <DealHead trio={trio} deal={deal} />
        <p className="trio-text">
          Zaznacz swoje karty: {cards.size} z 13. Kart bota nie odkrywajcie: to te, których nikt nie zaznaczy.
        </p>
        {deal.problem == null ? null : <p className="live-error" role="alert">{deal.problem}</p>}

        <div className="trio-deck">
          {suits.map((color) => (
            <div key={color} className="trio-suit" role="group">
              <span className="trio-suit-mark"><SuitMark suit={color} /></span>
              <div className="trio-ranks">
                {ranks.map((value) => {
                  const code = codeOf(value, color);
                  const selected = cards.has(code);

                  // A drawn control without a word on it, like a cell of the bidding box, whose look it shares.
                  return (
                    <button
                      key={code}
                      type="button"
                      className="box-cell"
                      aria-pressed={selected}
                      aria-label={cardLabel({ value, color })}
                      disabled={!selected && cards.size >= 13}
                      onClick={() => toggle(code)}
                    >
                      {cardLabel({ value, color }).slice(0, -1)}
                    </button>
                  );
                })}
              </div>
            </div>
          ))}
        </div>
      </section>
      <Standings trio={trio} />
    </Frame>
  );
}
