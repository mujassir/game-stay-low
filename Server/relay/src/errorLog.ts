// Error messages without repeats: the same error from the same player is saved at most once a
// minute, and five times a day. Kept in memory, so it costs nothing and works when the database
// doesn't. Cloudflare may run several copies of the server, each counting for itself.

const AGAIN_AFTER_MS = 60_000;
const MOST = 5;
const FORGET_AFTER_MS = 86_400_000;
const MOST_KEPT = 5_000;

export class ErrorLog {
  private seen = new Map<string, { first: number; last: number; count: number }>();

  constructor(private readonly write: (what: string, message: string) => void = (what, message) => console.error(what, message)) {}

  /** `player`: the player ID, only to count by; it is never written. */
  add(player: string, what: string, error: unknown, now = Date.now()): void {
    const message = error instanceof Error ? error.message : "unknown";
    // The same error with another number in it (a time, an ID) is still the same error.
    const key = `${player}|${what}|${message.replace(/\d+/g, "#").slice(0, 200)}`;
    const old = this.seen.get(key);
    const entry = old && now - old.first < FORGET_AFTER_MS ? old : { first: now, last: -Infinity, count: 0 };
    if (entry.count >= MOST || now - entry.last < AGAIN_AFTER_MS) return;
    entry.last = now;
    entry.count += 1;
    // Last in the map: the ones longest unheard of go first.
    this.seen.delete(key);
    this.seen.set(key, entry);
    if (this.seen.size > MOST_KEPT) this.seen.delete(this.seen.keys().next().value!);
    this.write(what, message);
  }
}

export const errorLog = new ErrorLog();
