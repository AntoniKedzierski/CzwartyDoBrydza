import { useState } from 'react';
import type { TrioPlay } from '@/api/models';
import { CheckIcon } from '@/components/icons';
import { Button, ComboBoxField } from '@/ui';
import { whole, type TableProps } from '../table';

/** The declarer writes down how the play ended, and may correct it until the next deal. */
export function TricksForm({ play, tricks, tell, busy }: Pick<TableProps, 'tell' | 'busy'> & { play: TrioPlay; tricks: number | null }) {
  const [chosen, setChosen] = useState(tricks == null ? '' : String(tricks));
  const target = whole(play.contract.value ?? 0) + 6;

  const options = Array.from({ length: 14 }, (_, index) => 13 - index).map((taken) => ({
    value: String(taken),
    label: `${taken} · ${taken === target ? 'swoje' : taken > target ? `+${taken - target}` : `bez ${target - taken}`}`,
  }));

  return (
    <div className="trio-form">
      <ComboBoxField label="Lewy rozgrywającego" value={chosen} options={options} onChange={setChosen} placeholder="Wybierz" disabled={busy} />
      <Button icon={CheckIcon} disabled={busy || chosen === '' || chosen === String(tricks)} onClick={() => tell('EnterTrioTricks', Number(chosen))}>Zapisz wynik</Button>
    </div>
  );
}
