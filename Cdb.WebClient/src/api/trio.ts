import { getJson, getResponse } from './client';
import type { TrioInvitation, TrioState } from './models';

const route = '/trio';

/** Invitations that arrived before this page was open. Everything after that comes over the hub. */
export function listTrioInvitations(): Promise<TrioInvitation[]> {
  return getJson<TrioInvitation[]>(`${route}/invitations`);
}

/** The table for three this account is sitting at, or null when it is not at one. Answers 204 in that second case. */
export async function getTrio(): Promise<TrioState | null> {
  const response = await getResponse(`${route}/table`);
  return response.status === 204 ? null : ((await response.json()) as TrioState);
}
