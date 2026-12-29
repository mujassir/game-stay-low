// Players' reports about each other, one entry per reported player. The relay keeps reports 90 days.

import { json } from "../../Server/relay/src/http";
import { audit } from "./audit";
import type { Admin } from "./auth";
import type { Env } from "./env";
import { SUSPENDED } from "./players";

interface Reported {
  id: string;
  /** Null: deleted since. */
  name: string | null;
  avatar: string | null;
  reported_name: string;
  last: number;
  reporters: number;
  suspended: number;
  name_n: number;
  voice_n: number;
  cheating_n: number;
  other_n: number;
}

/** Open: a report came since the last review. The counts are of all that are kept. */
export async function reported(env: Env, all: boolean) {
  const [rows, reviews] = await Promise.all([
    env.GAME.prepare(
      // SQLite takes `reported_name` from the row with the newest `created`.
      `SELECT r.reported AS id, p.name, p.avatar, r.reported_name, max(r.created) AS last, count(DISTINCT r.reporter) AS reporters,
         p.id IS NOT NULL AND ${SUSPENDED} AS suspended,
         sum(r.reason = 'name') AS name_n, sum(r.reason = 'voice') AS voice_n, sum(r.reason = 'cheating') AS cheating_n, sum(r.reason = 'other') AS other_n
       FROM reports r LEFT JOIN profiles p ON p.id = r.reported GROUP BY r.reported ORDER BY last DESC`,
    ).all<Reported>(),
    env.ADMIN.prepare("SELECT player, at, admin FROM reviews").all<{ player: string; at: number; admin: string }>(),
  ]);
  const reviewed = new Map(reviews.results.map((row) => [row.player, row]));
  return rows.results
    .map(({ name_n, voice_n, cheating_n, other_n, suspended, ...row }) => {
      const review = reviewed.get(row.id);
      return {
        ...row,
        suspended: suspended === 1,
        reasons: { name: name_n, voice: voice_n, cheating: cheating_n, other: other_n },
        open: !review || review.at < row.last,
        reviewed: review ? { at: review.at, by: review.admin } : null,
      };
    })
    .filter((row) => all || row.open);
}

export const listReports = async (env: Env, all: boolean) => ({ players: (await reported(env, all)).slice(0, 300) });

export async function reviewReports(env: Env, me: Admin, player: string): Promise<Response> {
  await env.ADMIN.prepare("INSERT INTO reviews (player, at, admin) VALUES (?, ?, ?) ON CONFLICT DO UPDATE SET at = excluded.at, admin = excluded.admin")
    .bind(player, Date.now(), me.email)
    .run();
  await audit(env, me.email, "reviewed reports", player);
  return json({});
}
