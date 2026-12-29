// Recently played players, blocks and reports (#66, #71), in D1.

import { forgetAsks, shownGame } from "./asks";
import type { Env } from "./env";
import { BadRequest, json, readJson } from "./http";
import { forgetInvites } from "./invites";
import { isOnline } from "./online";
import { forgetPushes } from "./push";
import { problem, type Relation } from "./profiles";

export const DAY_MS = 24 * 3600 * 1000;
export const RECENT_DAYS = 30;
const REPORT_DAYS = 90;
const MAX_RECENT = 30;
export const MAX_BLOCKS = 500;
export const MAX_REPORTS_A_DAY = 10;
const REASONS = ["name", "voice", "cheating", "other"];

/** `pid` came into an online room with `others`: each shows on the other's list. */
export async function recordPlayed(env: Env, pid: string, others: string[]): Promise<void> {
  const met = [...new Set(others)].filter((other) => other !== pid);
  if (met.length === 0) return;
  const now = Date.now();
  const save = env.DB.prepare("INSERT INTO recent (pid, other, played) VALUES (?, ?, ?) ON CONFLICT (pid, other) DO UPDATE SET played = excluded.played");
  await env.DB.batch([
    ...met.flatMap((other) => [save.bind(pid, other, now), save.bind(other, pid, now)]),
    env.DB.prepare("DELETE FROM recent WHERE pid = ? AND played < ?").bind(pid, now - RECENT_DAYS * DAY_MS),
  ]);
}

/** Once a day: recently played, reports, invites and push tokens past their time, as the privacy policy says. */
export async function forgetOld(env: Env, now = Date.now()): Promise<void> {
  await env.DB.batch([
    env.DB.prepare("DELETE FROM recent WHERE played < ?").bind(now - RECENT_DAYS * DAY_MS),
    env.DB.prepare("DELETE FROM reports WHERE created < ?").bind(now - REPORT_DAYS * DAY_MS),
    forgetInvites(env, now),
    forgetAsks(env, now),
    ...forgetPushes(env, now),
    env.DB.prepare("DELETE FROM email_codes WHERE sent < ?").bind(now - DAY_MS),
    env.DB.prepare("DELETE FROM checks WHERE day < ?").bind(Math.floor(now / DAY_MS) - 30),
  ]);
}

/** Suspended, on this phone or another with the same profile. */
export async function isBanned(env: Env, pid: string): Promise<boolean> {
  const row = await env.DB.prepare(
    `SELECT 1 FROM bans WHERE pid = ?1
       OR pid IN (SELECT pid FROM devices WHERE profile = (SELECT profile FROM devices WHERE pid = ?1))`,
  )
    .bind(pid)
    .first();
  return row !== null;
}

/** What a room asks before letting someone in. `blocks`: profiles blocked by them, or that blocked them. */
export async function roomPlayer(env: Env, pid: string): Promise<{ profile: string | null; banned: boolean; blocks: Set<string> }> {
  const [profile, banned, blocks] = await Promise.all([
    env.DB.prepare("SELECT profile FROM devices WHERE pid = ?").bind(pid).first<string>("profile"),
    isBanned(env, pid),
    env.DB.prepare(
      `SELECT b.blocked AS id FROM blocks b JOIN devices d ON d.profile = b.profile WHERE d.pid = ?1
       UNION SELECT b.profile FROM blocks b JOIN devices d ON d.profile = b.blocked WHERE d.pid = ?1`,
    )
      .bind(pid)
      .all<{ id: string }>(),
  ]);
  return { profile, banned, blocks: new Set(blocks.results.map((row) => row.id)) };
}

/** GET /v1/recent → {players: [{id, name, avatar, relation, played, online, game}]}, newest first, no blocked ones. */
export async function listRecent(env: Env, me: string): Promise<Response> {
  const rows = await env.DB.prepare(
    `SELECT p.id, p.name, p.avatar, coalesce(f.state, 'none') AS relation, max(r.played) AS played, p.seen, p.game
     FROM devices mine
     JOIN recent r ON r.pid = mine.pid
     JOIN devices theirs ON theirs.pid = r.other
     JOIN profiles p ON p.id = theirs.profile
     LEFT JOIN friends f ON f.profile = ?1 AND f.friend = p.id
     WHERE mine.profile = ?1 AND p.id != ?1 AND r.played >= ?2
       AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.profile = ?1 AND b.blocked = p.id) OR (b.profile = p.id AND b.blocked = ?1))
     GROUP BY p.id ORDER BY played DESC LIMIT ?3`,
  )
    .bind(me, Date.now() - RECENT_DAYS * DAY_MS, MAX_RECENT)
    .all<{ id: string; name: string; avatar: string | null; relation: Relation; played: number; seen: number; game: string | null }>();
  return json({ players: rows.results.map(({ seen, game, ...row }) => ({ ...row, online: isOnline(seen), game: shownGame(game, seen) })) });
}

/** GET /v1/blocks → {players: [{id, name, avatar}]}, the ones we blocked. */
export async function listBlocks(env: Env, me: string): Promise<Response> {
  const rows = await env.DB.prepare("SELECT p.id, p.name, p.avatar FROM blocks b JOIN profiles p ON p.id = b.blocked WHERE b.profile = ? ORDER BY b.since DESC")
    .bind(me)
    .all<{ id: string; name: string; avatar: string | null }>();
  return json({ players: rows.results });
}

/** POST /v1/blocks/<ID>: ends any friendship, and neither can find or ask the other. */
export async function block(env: Env, me: string, other: string): Promise<Response> {
  if (other === me) return problem("That's your own ID.", 400);
  const them = await env.DB.prepare("SELECT id FROM profiles WHERE id = ?").bind(other).first();
  if (!them) return problem("No player has that ID.", 404);
  const count = await env.DB.prepare("SELECT count(*) AS n FROM blocks WHERE profile = ?").bind(me).first<number>("n");
  if (count! >= MAX_BLOCKS) return problem("Your block list is full.", 409);
  await env.DB.batch([
    env.DB.prepare("INSERT INTO blocks (profile, blocked, since) VALUES (?, ?, ?) ON CONFLICT DO NOTHING").bind(me, other, Date.now()),
    env.DB.prepare("DELETE FROM friends WHERE (profile = ?1 AND friend = ?2) OR (profile = ?2 AND friend = ?1)").bind(me, other),
  ]);
  return json({});
}

export async function unblock(env: Env, me: string, other: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM blocks WHERE profile = ? AND blocked = ?").bind(me, other).run();
  return json({});
}

/**
 * POST /v1/reports/<ID> {reason}: saved for review (README, "Reports"). Only about someone
 * we shared a room with, or who is a friend or asked to be. A second report about the same
 * player that day replaces the first.
 */
export async function report(request: Request, env: Env, me: string, other: string): Promise<Response> {
  const { reason } = await readJson(request);
  if (typeof reason !== "string" || !REASONS.includes(reason)) throw new BadRequest("bad reason");
  const now = Date.now();
  const day = Math.floor(now / DAY_MS);
  const them = await env.DB.prepare(
    `SELECT p.name FROM profiles p WHERE p.id = ?2 AND p.id != ?1 AND (
       EXISTS (SELECT 1 FROM friends WHERE profile = ?1 AND friend = ?2)
       OR EXISTS (SELECT 1 FROM devices mine JOIN recent r ON r.pid = mine.pid JOIN devices theirs ON theirs.pid = r.other
                  WHERE mine.profile = ?1 AND theirs.profile = ?2))`,
  )
    .bind(me, other)
    .first<{ name: string }>();
  if (!them) return problem("You can only report players you played with.", 403);
  const today = await env.DB.prepare("SELECT count(*) AS n FROM reports WHERE reporter = ? AND day = ? AND reported != ?").bind(me, day, other).first<number>("n");
  if (today! >= MAX_REPORTS_A_DAY) return problem("You've sent a lot of reports today. Try again tomorrow.", 429);
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO reports (reporter, reported, day, reason, reported_name, created) VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT DO UPDATE SET reason = excluded.reason, reported_name = excluded.reported_name, created = excluded.created`,
    ).bind(me, other, day, reason, them.name, now),
    env.DB.prepare("DELETE FROM reports WHERE created < ?").bind(now - REPORT_DAYS * DAY_MS),
  ]);
  return json({});
}
