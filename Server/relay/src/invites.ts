// Friends asked into a game, in D1. The apps hear of them on their live line (inbox.ts) or ask;
// there are no push notifications.

import { DAY_MS, RECENT_DAYS } from "./safety";
import type { Env } from "./env";
import { BadRequest, json, readJson, string } from "./http";
import { saveSeen } from "./online";
import { problem } from "./profiles";

/** After this the captain has most likely gone. */
export const INVITE_MINUTES = 5;
const INVITE_MS = INVITE_MINUTES * 60 * 1000;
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
const mayInvite = (from: string, to: string, since: string) => `(
  EXISTS (SELECT 1 FROM friends WHERE profile = ${from} AND friend = ${to} AND state = 'friends')
  OR (EXISTS (SELECT 1 FROM devices a JOIN recent r ON r.pid = a.pid JOIN devices b ON b.pid = r.other
              WHERE a.profile = ${from} AND b.profile = ${to} AND r.played >= ${since})
      AND NOT EXISTS (SELECT 1 FROM blocks WHERE (profile = ${from} AND blocked = ${to}) OR (profile = ${to} AND blocked = ${from}))))`;
const recentSince = (now: number) => now - RECENT_DAYS * DAY_MS;

/** POST /v1/invites/<ID> {code}: asks a friend or recent player into the room with this code. */
export async function invite(request: Request, env: Env, me: string, other: string): Promise<Response> {
  const code = string(await readJson(request), "code", 6);
  if (!CODE.test(code)) throw new BadRequest("bad code");
  if (!(await env.FRIEND_LIMIT.limit({ key: `invite:${me}` })).success) return problem("Too many invites. Try again in a minute.", 429);
  const now = Date.now();
  const saved = await env.DB.prepare(
    `INSERT INTO invites (profile, sender, code, sent)
     SELECT ?1, ?2, ?3, ?4 WHERE ${mayInvite("?2", "?1", "?5")}
     ON CONFLICT (profile, sender) DO UPDATE SET code = excluded.code, sent = excluded.sent`,
  )
    .bind(other, me, code, now, recentSince(now))
    .run();
  return saved.meta.changes > 0 ? json({}) : problem("You can only invite friends and players from your recent games.", 403);
}

/**
 * GET /v1/invites → {invites: [{id, name, avatar, code, friend}], requests: [{id, name, avatar}], slow}, newest first.
 * What waits for an answer, in one call as the apps ask every few seconds: games
 * (`name` is our nickname for a friend, if any) and friend requests.
 */
export async function listInvites(env: Env, me: string, now = Date.now(), counts = Math.random() < 1 / COUNT_EVERY): Promise<Response> {
  const day = Math.floor(now / DAY_MS);
  const today = env.DB.prepare("SELECT count FROM checks WHERE day = ?").bind(day);
  const count = env.DB.prepare("INSERT INTO checks (day, count) VALUES (?1, ?2) ON CONFLICT (day) DO UPDATE SET count = count + ?2").bind(day, COUNT_EVERY);
  const [games, people, checks] = await env.DB.batch<{ friend?: number; count?: number }>([
    ...lookups(env, me, now),
    today,
    saveSeen(env, me, now),
    ...(counts ? [count] : []),
  ]);
  return json({ ...lists(games.results, people.results), slow: (checks.results[0]?.count ?? 0) >= FAST_CHECKS_A_DAY });
}

/** The same lists for the live line (inbox.ts), which doesn't show anyone online. */
export async function waiting(env: Env, me: string, now = Date.now()) {
  const [games, people] = await env.DB.batch<{ friend?: number }>(lookups(env, me, now));
  return lists(games.results, people.results);
}

const lists = (games: { friend?: number }[], requests: unknown[]) => ({ invites: games.map((game) => ({ ...game, friend: game.friend === 1 })), requests });

function lookups(env: Env, me: string, now: number): [D1PreparedStatement, D1PreparedStatement] {
  const invites = env.DB.prepare(
    `SELECT p.id, coalesce(f.nickname, p.name) AS name, p.avatar, i.code, f.friend IS NOT NULL AS friend FROM invites i
     JOIN profiles p ON p.id = i.sender
     LEFT JOIN friends f ON f.profile = i.profile AND f.friend = i.sender AND f.state = 'friends'
     WHERE i.profile = ?1 AND i.sent >= ?2 AND ${mayInvite("i.sender", "i.profile", "?3")} ORDER BY i.sent DESC`,
  )
    .bind(me, now - INVITE_MS, recentSince(now));
  const requests = env.DB.prepare(
    `SELECT p.id, p.name, p.avatar FROM friends f JOIN profiles p ON p.id = f.friend
     WHERE f.profile = ? AND f.state = 'received' ORDER BY f.since DESC LIMIT 20`,
  ).bind(me);
  return [invites, requests];
}

/** DELETE /v1/invites/<ID>: answered, yes or no. */
export async function clearInvite(env: Env, me: string, sender: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM invites WHERE profile = ? AND sender = ?").bind(me, sender).run();
  return json({});
}

/** DELETE /v1/invites/<ID>/sent: takes back our own invite to that friend. */
export async function takeBackInvite(env: Env, me: string, friend: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM invites WHERE profile = ? AND sender = ?").bind(friend, me).run();
  return json({});
}

/** Past their time. */
export const forgetInvites = (env: Env, now: number) => env.DB.prepare("DELETE FROM invites WHERE sent < ?").bind(now - INVITE_MS);
