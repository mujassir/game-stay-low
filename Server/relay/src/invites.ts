// Friends asked into a game, in D1. The apps hear of them on their live line (inbox.ts) or ask;
// a phone without the game open gets a push notification (push.ts).

import { askLookups, shownAsk } from "./asks";
import { DAY_MS, RECENT_DAYS } from "./safety";
import type { Env } from "./env";
import { BadRequest, json, readJson, string } from "./http";
import { ONLINE_MS, isOnline, saveSeen } from "./online";
import { problem } from "./profiles";
import { push } from "./push";

/** After this the captain has most likely gone. */
export const INVITE_MINUTES = 5;
export const INVITE_MS = INVITE_MINUTES * 60 * 1000;
/** For someone who can't answer now, in a game or another team, as long as the sender is still there. */
export const BUSY_INVITE_MINUTES = 30;
export const BUSY_INVITE_MS = BUSY_INVITE_MINUTES * 60 * 1000;

/** What the asked player's phone says of itself (#98). Only the sender sees it, and only for their invite. */
const STATUSES = ["free", "playing", "team"];
const BUSY = "('playing', 'team')";
/** What the sender's app shows. */
type Shown = "invited" | "playing" | "team" | "declined" | "offline";

/** SQL: this invite still counts. Placeholders: 5 minutes ago, 30 minutes ago; `seen` is when the sender was. */
const counts = (soon: string, late: string, online: string, seen: string) =>
  `(i.sent >= ${soon} OR (i.status IN ${BUSY} AND i.sent >= ${late} AND ${seen} > ${online}))`;
/**
 * Past this many a day the apps are told to ask only every 5 seconds, until midnight UTC. Leaves
 * room for everything else in the free plan's 100,000 requests a day; the paid plan's 10 million
 * a month allow about 266,000.
 */
export const FAST_CHECKS_A_DAY = 60_000;
/** Only one check in this many writes the count, for all of them. */
const COUNT_EVERY = 20;
const CODE = /^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$/;

/**
 * `from` may ask `to` into a game: friends, or in an online game together lately, unless one
 * blocked the other. SQL, given placeholders or columns.
 */
export const mayInvite = (from: string, to: string, since: string) => `(
  EXISTS (SELECT 1 FROM friends WHERE profile = ${from} AND friend = ${to} AND state = 'friends')
  OR (EXISTS (SELECT 1 FROM devices a JOIN recent r ON r.pid = a.pid JOIN devices b ON b.pid = r.other
              WHERE a.profile = ${from} AND b.profile = ${to} AND r.played >= ${since})
      AND NOT EXISTS (SELECT 1 FROM blocks WHERE (profile = ${from} AND blocked = ${to}) OR (profile = ${to} AND blocked = ${from}))))`;
export const recentSince = (now: number) => now - RECENT_DAYS * DAY_MS;

/** POST /v1/invites/<ID> {code}: asks a friend or recent player into the room with this code. */
export async function invite(request: Request, env: Env, me: string, other: string): Promise<Response> {
  const code = string(await readJson(request), "code", 6);
  if (!CODE.test(code)) throw new BadRequest("bad code");
  if (!(await env.FRIEND_LIMIT.limit({ key: `invite:${me}` })).success) return problem("Too many invites. Try again in a minute.", 429);
  const now = Date.now();
  const saved = await env.DB.prepare(
    `INSERT INTO invites (profile, sender, code, sent)
     SELECT ?1, ?2, ?3, ?4 WHERE ${mayInvite("?2", "?1", "?5")}
     ON CONFLICT (profile, sender) DO UPDATE SET code = excluded.code, sent = excluded.sent, status = NULL`,
  )
    .bind(other, me, code, now, recentSince(now))
    .run();
  if (saved.meta.changes === 0) return problem("You can only invite friends and players from your recent games.", 403);
  // The yes to their ask, if they had one.
  await env.DB.prepare("DELETE FROM asks WHERE profile = ? AND sender = ?").bind(me, other).run();
  push(env, other, me, "invite", now + INVITE_MS);
  return json({});
}

/**
 * GET /v1/invites → {invites: [{id, name, avatar, code, friend}], requests: [{id, name, avatar}], sent: [{id, code, status}],
 * asks: [{id, name, publicName, avatar, friend}], asked: [{id, status}], slow}, newest first.
 * What waits for an answer, in one call as the apps ask every few seconds: games
 * (`name` is our nickname for a friend, if any) and friend requests. `sent`: how those we asked stand.
 * `asks`: who wants to join our team, first come first; `asked`: how the one whose team we asked stands.
 */
export async function listInvites(env: Env, me: string, now = Date.now(), counts = Math.random() < 1 / COUNT_EVERY): Promise<Response> {
  const day = Math.floor(now / DAY_MS);
  const today = env.DB.prepare("SELECT count FROM checks WHERE day = ?").bind(day);
  const count = env.DB.prepare("INSERT INTO checks (day, count) VALUES (?1, ?2) ON CONFLICT (day) DO UPDATE SET count = count + ?2").bind(day, COUNT_EVERY);
  const [games, people, sent, asks, asked, checks] = await env.DB.batch<Row & { count?: number }>([
    ...lookups(env, me, now),
    today,
    saveSeen(env, me, now),
    ...(counts ? [count] : []),
  ]);
  return json({ ...lists(games.results, people.results, sent.results, asks.results, asked.results, now), slow: (checks.results[0]?.count ?? 0) >= FAST_CHECKS_A_DAY });
}

/** The same lists for the live line (inbox.ts), which doesn't show anyone online. */
export async function waiting(env: Env, me: string, now = Date.now()) {
  const [games, people, sent, asks, asked] = await env.DB.batch<Row>(lookups(env, me, now));
  return lists(games.results, people.results, sent.results, asks.results, asked.results, now);
}

interface Row {
  id: string;
  friend?: number;
  code?: string;
  status?: string | null;
  seen?: number;
  game?: string | null;
}

const lists = (games: Row[], requests: Row[], sent: Row[], asks: Row[], asked: Row[], now: number) => ({
  invites: games.map((game) => ({ ...game, friend: game.friend === 1 })),
  requests,
  sent: sent.map(({ id, code, status, seen }) => ({ id, code, status: shown(status ?? null, isOnline(seen ?? 0, now)) })),
  asks: asks.map((ask) => ({ ...ask, friend: ask.friend === 1 })),
  asked: asked.map(({ id, status, game, seen }) => ({ id, status: shownAsk(status ?? null, game ?? null, seen ?? 0) })),
});

function shown(status: string | null, online: boolean): Shown {
  if (status === "no") return "declined";
  if (!online) return "offline";
  return status === "playing" || status === "team" ? status : "invited";
}

function lookups(env: Env, me: string, now: number): D1PreparedStatement[] {
  const invites = env.DB.prepare(
    `SELECT p.id, coalesce(f.nickname, p.name) AS name, p.avatar, i.code, f.friend IS NOT NULL AS friend FROM invites i
     JOIN profiles p ON p.id = i.sender
     LEFT JOIN friends f ON f.profile = i.profile AND f.friend = i.sender AND f.state = 'friends'
     WHERE i.profile = ?1 AND i.status IS NOT 'no' AND ${counts("?2", "?4", "?5", "p.seen")} AND ${mayInvite("i.sender", "i.profile", "?3")} ORDER BY i.sent DESC`,
  )
    .bind(me, now - INVITE_MS, recentSince(now), now - BUSY_INVITE_MS, now - ONLINE_MS);
  // We ask, so we're here.
  const sent = env.DB.prepare(
    `SELECT i.profile AS id, i.code, i.status, p.seen FROM invites i JOIN profiles p ON p.id = i.profile
     WHERE i.sender = ?1 AND ${counts("?2", "?4", "0", "1")} AND ${mayInvite("i.sender", "i.profile", "?3")} ORDER BY i.sent DESC`,
  ).bind(me, now - INVITE_MS, recentSince(now), now - BUSY_INVITE_MS);
  const requests = env.DB.prepare(
    `SELECT p.id, p.name, p.avatar FROM friends f JOIN profiles p ON p.id = f.friend
     WHERE f.profile = ? AND f.state = 'received' ORDER BY f.since DESC LIMIT 20`,
  ).bind(me);
  return [invites, requests, sent, ...askLookups(env, me, now)];
}

/**
 * POST /v1/invites {status}: `free`, `playing` or `team`, from an app with an invite waiting, whenever
 * it changes. Back from a game they get the whole time to answer. Returns who should hear of it.
 */
export async function reportStatus(request: Request, env: Env, me: string, now = Date.now()): Promise<string[]> {
  const status = string(await readJson(request), "status", 10);
  if (!STATUSES.includes(status)) throw new BadRequest("bad status");
  const changed = await env.DB.prepare(
    `UPDATE invites AS i SET sent = CASE WHEN ?2 = 'free' AND i.status IN ${BUSY} THEN ?3 ELSE i.sent END, status = ?2
     WHERE i.profile = ?1 AND i.status IS NOT 'no' AND i.status IS NOT ?2
       AND ${counts("?4", "?5", "?6", "(SELECT seen FROM profiles WHERE id = i.sender)")}
     RETURNING sender`,
  )
    .bind(me, status, now, now - INVITE_MS, now - BUSY_INVITE_MS, now - ONLINE_MS)
    .all<{ sender: string }>();
  return changed.results.map((row) => row.sender);
}

/** DELETE /v1/invites/<ID>: answered. With `?declined=1` it was a no, which the sender is told. */
export async function clearInvite(env: Env, me: string, sender: string, declined: boolean): Promise<Response> {
  if (declined) await env.DB.prepare("UPDATE invites SET status = 'no' WHERE profile = ? AND sender = ?").bind(me, sender).run();
  else await env.DB.prepare("DELETE FROM invites WHERE profile = ? AND sender = ?").bind(me, sender).run();
  return json({});
}

/** DELETE /v1/invites/<ID>/sent: takes back our own invite to that friend. */
export async function takeBackInvite(env: Env, me: string, friend: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM invites WHERE profile = ? AND sender = ?").bind(friend, me).run();
  return json({});
}

/** Past their time. */
export const forgetInvites = (env: Env, now: number) =>
  env.DB.prepare(`DELETE FROM invites WHERE sent < ?1 OR (sent < ?2 AND coalesce(status, '') NOT IN ${BUSY})`).bind(now - BUSY_INVITE_MS, now - INVITE_MS);
