export interface Env {
  /** Admins, their sessions, the audit log. */
  ADMIN: D1Database;
  /** The relay's database: players, friends, reports (../Server/relay/migrations). */
  GAME: D1Database;
  ASSETS: Fetcher;
  EMAIL: SendEmail;
  LOGIN_LIMIT: RateLimit;
  MAIL_FROM: string;
  RELAY_URL: string;
}

export const DAY_MS = 24 * 3600 * 1000;
