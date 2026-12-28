// Who has the game open now: the green dot for friends and recently played players. The apps
// ask for invites every few seconds, or every half minute with a live line (inbox.ts); that counts
// as being seen, and so does opening a line. Closing the last one, as the app does when it's put
// away, ends it at once; a phone that lost its connection goes after ONLINE_MS. Only "online now"
// leaves the server, never the time.

import type { Env } from "./env";

/** Two missed calls with a live line, and a little. */
export const ONLINE_MS = 75_000;
/** Not every call is worth a write. */
const SAVE_MS = 20_000;

export const saveSeen = (env: Env, me: string, now: number) => env.DB.prepare("UPDATE profiles SET seen = ?1 WHERE id = ?2 AND seen <= ?1 - ?3").bind(now, me, SAVE_MS);

/** The live line opened, or the last one closed. */
export const saveOpen = (env: Env, me: string, open: boolean, now = Date.now()) =>
  open
    ? env.DB.prepare("UPDATE profiles SET seen = max(seen, ?1) WHERE id = ?2").bind(now, me)
    : env.DB.prepare("UPDATE profiles SET seen = min(seen, ?1) WHERE id = ?2").bind(now - ONLINE_MS, me);

export const isOnline = (seen: number, now = Date.now()) => seen > now - ONLINE_MS;
