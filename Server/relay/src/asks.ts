// Asking to join someone's online team, in D1. A yes is an ordinary invite from them (invites.ts),
// which the asking app takes by itself: places and rules stay with the team's own phones.

import type { Env } from "./env";
import { BadRequest, json, readJson, string } from "./http";
import { BUSY_INVITE_MS, INVITE_MS, mayInvite, recentSince } from "./invites";
import { ONLINE_MS, isOnline } from "./online";
import { problem } from "./profiles";

export type Game = "open" | "playing" | "full";
const GAMES = ["open", "playing", "full"];
/** After a no, the same player isn't asked again for this long. */
export const NO_MS = 60_000;
/** What the asking app shows. */
type Shown = "asked" | "playing" | "accepted" | "declined" | "full" | "gone";

/** What others may see: nothing of someone who isn't here. */
export const shownGame = (game: string | null, seen: number): Game | null => (isOnline(seen) && game ? (game as Game) : null);

/** SQL: this ask (`q`, as `mayInvite` has its own `a`) still counts. `game` is the asked player's, `seen` the sender's. Placeholders: 5 minutes ago, 30 minutes ago, online since. */
const counts = (soon: string, late: string, online: string, game: string, seen: string) =>
  `(q.sent >= ${soon} OR (${game} = 'playing' AND q.sent >= ${late} AND ${seen} > ${online}))`;

/** POST /v1/asks/<ID>: may we join your team? One at a time. Returns who else should hear: the one asked before. */
export async function ask(env: Env, me: string, other: string, now = Date.now()): Promise<{ response: Response; dropped: string[] }> {
  const no = (text: string, status: number) => ({ response: problem(text, status), dropped: [] });
  if (!(await env.FRIEND_LIMIT.limit({ key: `ask:${me}` })).success) return no("Too many requests. Try again in a minute.", 429);
  const them = await env.DB.prepare(`SELECT p.game, p.seen, q.status, q.sent FROM profiles p LEFT JOIN asks q ON q.profile = p.id AND q.sender = ?1 WHERE p.id = ?2 AND ${mayInvite("?1", "?2", "?3")}`)
    .bind(me, other, recentSince(now))
    .first<{ game: string | null; seen: number; status: string | null; sent: number | null }>();
  if (!them) return no("You can only join friends and players from your recent games.", 403);
  const game = shownGame(them.game, them.seen);
  if (!game) return no("They aren't in a team any more.", 409);
  if (game === "full") return no("Their team is full now.", 409);
  if (them.status === "no" && them.sent! > now - NO_MS) return no("They said not now. Try again in a minute.", 429);
  const [dropped] = await env.DB.batch<{ profile: string }>([
    env.DB.prepare("DELETE FROM asks WHERE sender = ? AND profile != ? AND status IS NOT 'no' RETURNING profile").bind(me, other),
    env.DB.prepare("INSERT INTO asks (profile, sender, sent) VALUES (?, ?, ?) ON CONFLICT (profile, sender) DO UPDATE SET sent = excluded.sent, status = NULL").bind(other, me, now),
  ]);
  return { response: json({}), dropped: dropped.results.map((row) => row.profile) };
}

/** DELETE /v1/asks/<ID>?answer=yes|no: our answer. After a yes the app sends its invite, which ends the ask. */
export async function answerAsk(request: Request, env: Env, me: string, sender: string, now = Date.now()): Promise<Response> {
  const answer = new URL(request.url).searchParams.get("answer");
  if (answer !== "yes" && answer !== "no") throw new BadRequest("bad answer");
  await env.DB.prepare("UPDATE asks SET status = ?1, sent = ?2 WHERE profile = ?3 AND sender = ?4").bind(answer, now, me, sender).run();
  return json({});
}

/** DELETE /v1/asks/<ID>/sent: we don't want to any more. A no stays, so it can't be asked away. */
export async function takeBackAsk(env: Env, me: string, other: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM asks WHERE profile = ? AND sender = ? AND status IS NOT 'no'").bind(other, me).run();
  return json({});
}

/**
 * POST /v1/game {game}: `open`, `playing`, `full` or `none`, from the app when it starts and whenever
 * it changes. After a match those who asked get the whole time. Returns who should hear of it.
 */
export async function reportGame(request: Request, env: Env, me: string, now = Date.now()): Promise<string[]> {
  const said = string(await readJson(request), "game", 10);
  if (said !== "none" && !GAMES.includes(said)) throw new BadRequest("bad game");
  const game = said === "none" ? null : said;
  const before = await env.DB.prepare("SELECT game FROM profiles WHERE id = ?").bind(me).first<{ game: string | null }>();
  if (before?.game === game) return [];
  const live = counts("?2", "?3", "?4", "?5", "(SELECT seen FROM profiles WHERE id = q.sender)");
  const [waiting] = await env.DB.batch<{ sender: string }>([
    env.DB.prepare(`UPDATE asks AS q SET sent = CASE WHEN ?5 = 'playing' AND ?6 = 'open' THEN ?7 ELSE q.sent END WHERE q.profile = ?1 AND q.status IS NULL AND ${live} RETURNING sender`)
      .bind(me, now - INVITE_MS, now - BUSY_INVITE_MS, now - ONLINE_MS, before?.game ?? "", game ?? "", now),
    env.DB.prepare("UPDATE profiles SET game = ? WHERE id = ?").bind(game, me),
  ]);
  return waiting.results.map((row) => row.sender);
}

/** For the lists of what waits (invites.ts): who asks us, and how the one we asked stands. */
export function askLookups(env: Env, me: string, now: number): [D1PreparedStatement, D1PreparedStatement] {
  const times = [now - INVITE_MS, now - BUSY_INVITE_MS, now - ONLINE_MS, recentSince(now)];
  return [
    env.DB.prepare(
      `SELECT p.id, coalesce(f.nickname, p.name) AS name, p.name AS publicName, p.avatar, f.friend IS NOT NULL AS friend FROM asks q
       JOIN profiles p ON p.id = q.sender JOIN profiles mine ON mine.id = q.profile
       LEFT JOIN friends f ON f.profile = q.profile AND f.friend = q.sender AND f.state = 'friends'
       WHERE q.profile = ?1 AND q.status IS NULL AND ${counts("?2", "?3", "?4", "mine.game", "p.seen")} AND ${mayInvite("q.sender", "q.profile", "?5")} ORDER BY q.sent`,
    ).bind(me, ...times),
    // We ask, so we're here.
    env.DB.prepare(
      `SELECT p.id, q.status, p.game, p.seen FROM asks q JOIN profiles p ON p.id = q.profile
       WHERE q.sender = ?1 AND ${counts("?2", "?3", "?4", "p.game", "?4 + 1")} AND ${mayInvite("q.sender", "q.profile", "?5")} ORDER BY q.sent DESC`,
    ).bind(me, ...times),
  ];
}

export function shownAsk(status: string | null, game: string | null, seen: number): Shown {
  if (status === "no") return "declined";
  // Their last place may be the one kept for us.
  if (status === "yes") return "accepted";
  const now = shownGame(game, seen);
  return now === null ? "gone" : now === "open" ? "asked" : now;
}

export const forgetAsks = (env: Env, now: number) => env.DB.prepare("DELETE FROM asks WHERE sent < ?").bind(now - BUSY_INVITE_MS);
