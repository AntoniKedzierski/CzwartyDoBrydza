import type { TrioState } from '@/api/models';
import { toNumber } from '@/api/models';
import type { TrioCommand } from '@/realtime/contracts';

/*
 * The server leaves out whatever is null, though the generated types promise a null. What comes from it is therefore compared with `==`,
 * which takes a missing field and a null for the same thing.
 */

/** What every stage of the game is given: the table, a way to tell it something, and how the last thing said went. */
export interface TableProps {
  trio: TrioState;
  tell: (command: TrioCommand, ...args: unknown[]) => void;
  busy: boolean;
  error: string | null;
}

/** The generated models widen every integer to `number | string`; none of those at this table is ever missing. */
export function whole(value: number | string): number {
  return toNumber(value) ?? 0;
}

export function nameOf(trio: TrioState, player: number | string): string {
  return trio.players[whole(player)]?.name ?? '';
}

/** IMPs with their sign, since most of what they say is who gained. */
export function signed(points: number): string {
  return points > 0 ? `+${points}` : points < 0 ? `−${-points}` : '0';
}

/** Nothing is left to play. */
export function isOver(trio: TrioState): boolean {
  return trio.phase === 'Result' && trio.deal != null && whole(trio.deal.number) >= whole(trio.rounds);
}
