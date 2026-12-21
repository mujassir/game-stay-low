import type { Matchmaker } from "./matchmaker";
import type { PlayerKey } from "./playerKey";
import type { Room } from "./room";

export interface Env {
  ROOMS: DurableObjectNamespace<Room>;
  PLAYER_KEYS: DurableObjectNamespace<PlayerKey>;
  /** Quick Match queues (#64), one per mode and protocol version. */
  MATCHMAKER: DurableObjectNamespace<Matchmaker>;
  /** Player profiles and friends (#71). Schema in migrations/. */
  DB: D1Database;
  /** Per player: searches, and friend requests. */
  SEARCH_LIMIT: RateLimit;
  FRIEND_LIMIT: RateLimit;
  /** Signs challenges and player tokens. A secret: `wrangler secret put TOKEN_SECRET`. */
  TOKEN_SECRET: string;
  /** Team ID + "." + bundle ID, as App Attest hashes it. */
  APP_ID: string;
  /** Which App Attest environments to accept: "production" or "production,development". */
  ATTEST_ENVIRONMENTS: string;
  /** "true" on staging and local dev only: simulators get a token without App Attest. */
  ALLOW_DEV_PLAYERS: string;
  /** Realtime SFU app for voice chat (#63). Voice is off while either is missing. */
  REALTIME_APP_ID?: string;
  /** A secret: `wrangler secret put REALTIME_APP_SECRET`. */
  REALTIME_APP_SECRET?: string;
}
