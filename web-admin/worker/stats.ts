import { ONLINE_MS } from "../../Server/relay/src/online";
import { DAY_MS, type Env } from "./env";
import { FAST_CHECKS_A_DAY } from "./limits";
import { SUSPENDED } from "./players";
import { reported } from "./reports";

const DAYS = 30;

/** The dashboard. Days are UTC. */
export async function stats(env: Env) {
  const now = Date.now();
  const today = Math.floor(now / DAY_MS);
  const [[totals, daily, phones, reportDays], open] = await Promise.all([
    env.GAME.batch<Record<string, number>>([
      env.GAME.prepare(
        `SELECT count(*) AS players, coalesce(sum(created >= ?1), 0) AS new_today, coalesce(sum(created > ?2), 0) AS new_week,
           coalesce(sum(seen > ?3), 0) AS online, coalesce(sum(seen > ?3 AND game IS NOT NULL), 0) AS in_team,
           coalesce(sum(seen > ?4), 0) AS active_day, coalesce(sum(seen > ?2), 0) AS active_week,
           coalesce(sum(${SUSPENDED}), 0) AS suspended FROM profiles p`,
      ).bind(today * DAY_MS, now - 7 * DAY_MS, now - ONLINE_MS, now - DAY_MS),
      env.GAME.prepare("SELECT created / 86400000 AS day, count(*) AS n FROM profiles WHERE created >= ? GROUP BY day").bind((today - DAYS + 1) * DAY_MS),
      env.GAME.prepare("SELECT coalesce(sum(platform = 'fcm'), 0) AS android, coalesce(sum(platform != 'fcm'), 0) AS iphone FROM push_tokens"),
      env.GAME.prepare("SELECT day, count(*) AS n FROM reports WHERE day > ? GROUP BY day").bind(today - DAYS),
    ]),
    reported(env, false),
  ]);
  const series = (rows: Record<string, number>[]) => {
    const byDay = new Map(rows.map((row) => [row.day, row.n]));
    return Array.from({ length: DAYS }, (_, i) => ({ day: (today - DAYS + 1 + i) * DAY_MS, n: byDay.get(today - DAYS + 1 + i) ?? 0 }));
  };
  return { ...totals.results[0], open_reports: open.length, push: phones.results[0], new_players: series(daily.results), reports: series(reportDays.results) };
}

/** The relay's health and what its database holds. */
export async function system(env: Env) {
  const started = Date.now();
  const relay = await fetch(`${env.RELAY_URL}/health`, { signal: AbortSignal.timeout(5000) }).then(
    async (response) => {
      await response.body?.cancel();
      return { ok: response.ok, status: response.status, ms: Date.now() - started };
    },
    () => ({ ok: false, status: null, ms: null }),
  );
  const tables = ["profiles", "devices", "links", "friends", "recent", "blocks", "reports", "bans", "invites", "asks", "push_tokens"];
  const counts = await env.GAME.batch<{ n: number }>(tables.map((table) => env.GAME.prepare(`SELECT count(*) AS n FROM ${table}`)));
  const checks = await env.GAME.prepare("SELECT count FROM checks WHERE day = ?").bind(Math.floor(Date.now() / DAY_MS)).first<number>("count");
  return {
    relay: { url: env.RELAY_URL, ...relay },
    tables: tables.map((name, i) => ({ name, rows: counts[i].results[0].n })),
    checks: { today: checks ?? 0, limit: FAST_CHECKS_A_DAY },
  };
}
