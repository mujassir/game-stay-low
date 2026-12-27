import type { Inbox } from "./inbox";
import type { Matchmaker } from "./matchmaker";
import type { PlayerKey } from "./playerKey";
import type { Room } from "./room";

export interface Env {
  ROOMS: DurableObjectNamespace<Room>;
  PLAYER_KEYS: DurableObjectNamespace<PlayerKey>;
  /** Quick Match queues (#64), one per mode and protocol version. */
  MATCHMAKER: DurableObjectNamespace<Matchmaker>;
  /** Live lines for invites, one per profile. */
  INBOXES: DurableObjectNamespace<Inbox>;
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
  /** Android sign-in (Play Integrity). It is off while any of the three is missing. */
  ANDROID_PACKAGE?: string;
  /** SHA-256 of Play's app signing certificate, base64url; more than one with commas. */
  ANDROID_CERTIFICATES?: string;
  /** A Google Cloud service account's JSON key. A secret: `wrangler secret put PLAY_SERVICE_ACCOUNT`. */
  PLAY_SERVICE_ACCOUNT?: string;
  /** Push notifications to iPhones: an APNs auth key (the .p8 file's text) and its ID. Secrets; off while either is missing. */
  APNS_KEY?: string;
  APNS_KEY_ID?: string;
  /** Push notifications to Android: a Firebase service account's JSON key. A secret; off while missing. */
  FCM_SERVICE_ACCOUNT?: string;
  /** Realtime SFU app for voice chat (#63). Voice is off while either is missing. */
  REALTIME_APP_ID?: string;
  /** A secret: `wrangler secret put REALTIME_APP_SECRET`. */
  REALTIME_APP_SECRET?: string;
}
