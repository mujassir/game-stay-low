// Player profiles, friends and friend search (#71), in D1. A profile belongs to the player,
// not the phone: the App Attest id in the token (`pid`) points to it, and a secret kept in
// the phone's Keychain gets it back when a reinstall makes a new App Attest key.
// Players only ever see each other's public ID and name, never a `pid`.

import { answerAsk, ask, reportGame, shownGame, takeBackAsk } from "./asks";
import { sha256, toBase64Url, utf8 } from "./bytes";
import type { Env } from "./env";
import { isGoldenId, makePlainId } from "./goldenIds";
import { BadRequest, json, readJson, string } from "./http";
import { openInbox, ring } from "./inbox";
import { forgetLinks, handleLinks } from "./links";
import { clearInvite, invite, listInvites, reportStatus, takeBackInvite } from "./invites";
import { cleanName, isOffensive, nameKey } from "./names";
import { isOnline } from "./online";
import { deletePushes, forgetPush, push, savePush } from "./push";
import { block, isBanned, listBlocks, listRecent, report, unblock } from "./safety";

/** No look-alikes (I, L, O, 0, 1), like room codes. Players from before 2027 keep their 8 characters. */
const PLAYER_ID = /^(?:[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{6}|[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{8})$/;
const SECRET = /^[A-Za-z0-9_-]{43}$/;

export const MAX_FRIENDS = 200;
export const MAX_SENT = 50;
export const MAX_RESULTS = 20;
/** A phone that's off this long hears of a friend request when the game is opened. */
const REQUEST_PUSH_MS = 24 * 60 * 60 * 1000;
const MIN_NAME_QUERY = 2;
const AVATAR = /^[a-z]{1,20}$/;
const GENDERS = ["male", "female"];

export interface Profile {
  id: string;
  name: string;
  findable: number;
  avatar: string | null;
  gender: string | null;
}

const BANNED = "This player is suspended for breaking the rules. Contact support if you think that's a mistake.";

/** What strangers may see of someone. */
type Listed = Pick<Profile, "id" | "name" | "avatar">;

export type Relation = "none" | "friends" | "sent" | "received";

export const publicProfile = (p: Profile) => ({ id: p.id, name: p.name, findable: p.findable === 1, avatar: p.avatar, gender: p.gender });
export const problem = (error: string, status: number) => json({ error }, {}, status);

/** A new player's ID: plain, never one of the golden ones kept for later (src/goldenIds.ts). */
export const makePlayerId = makePlainId;

/** "7kq4-m2xp" as typed → "7KQ4M2XP", or null when it can't be an ID. */
export function cleanPlayerId(text: string): string | null {
  const id = text.toUpperCase().replace(/[\s-]/g, "");
  return PLAYER_ID.test(id) ? id : null;
}

/** A new ID nobody has, and never a golden one. Short IDs do clash now and then. */
export async function freePlayerId(env: Env, make: () => string = makePlayerId): Promise<string> {
  for (let tries = 0; tries < 5; tries++) {
    const id = make();
    if (isGoldenId(id)) continue;
    // Not one a player has, or had before joining two profiles into one.
    if (!(await env.DB.prepare("SELECT 1 FROM profiles WHERE id = ?1 UNION ALL SELECT 1 FROM retired_ids WHERE id = ?1").bind(id).first())) return id;
  }
  throw new Error("no free player ID");
}

/** Neither player `a` nor `b` (SQL) has blocked the other. */
const notBlocked = (a: string, b: string) =>
  `NOT EXISTS (SELECT 1 FROM blocks WHERE (profile = ${a} AND blocked = ${b}) OR (profile = ${b} AND blocked = ${a}))`;

/** The routes about players and what they are to each other; null when it's another path. */
export async function handleProfiles(request: Request, env: Env, path: string, pid: () => Promise<string | null>): Promise<Response | null> {
  const sent = /^\/v1\/(invites|asks)\/([^/]+)\/sent$/.exec(path);
  const one = /^\/v1\/(friends|blocks|reports|invites|asks)\/([^/]+)$/.exec(path);
  const links = path === "/v1/links" || path.startsWith("/v1/links/");
  if (!one && !sent && !links && !["/v1/profile", "/v1/players/search", "/v1/friends", "/v1/recent", "/v1/blocks", "/v1/invites", "/v1/game", "/v1/inbox", "/v1/push"].includes(path)) return null;
  const player = await pid();
  if (!player) return problem("sign in again", 401);
  // Suspended players can still delete their profile.
  if (!(path === "/v1/profile" && request.method === "DELETE") && (await isBanned(env, player))) return problem(BANNED, 403);

  if (path === "/v1/profile" && request.method === "POST") return saveProfile(request, env, player);

  const me = await profileOf(env, player);
  if (!me) return problem("no profile", 404);
  if (path === "/v1/profile" && request.method === "DELETE") return deleteProfile(env, me.id);
  if (links) return handleLinks(request, env, path, player, me);
  if (path === "/v1/players/search" && request.method === "POST") return search(request, env, me.id);
  if (path === "/v1/friends" && request.method === "GET") return listFriends(env, me.id);
  if (path === "/v1/recent" && request.method === "GET") return listRecent(env, me.id);
  if (path === "/v1/blocks" && request.method === "GET") return listBlocks(env, me.id);
  if (path === "/v1/invites" && request.method === "GET") return listInvites(env, me.id);
  if (path === "/v1/invites" && request.method === "POST") {
    for (const sender of await reportStatus(request, env, me.id)) ring(env, sender);
    return json({});
  }
  if (path === "/v1/game" && request.method === "POST") {
    for (const sender of await reportGame(request, env, me.id)) ring(env, sender);
    return json({});
  }
  if (path === "/v1/push" && request.method === "PUT") return savePush(request, env, player);
  if (path === "/v1/push" && request.method === "DELETE") return forgetPush(env, player);
  if (path === "/v1/inbox" && request.method === "GET") {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return problem("expected a WebSocket", 426);
    return openInbox(request, env, player, me.id);
  }
  if (sent && request.method === "DELETE") {
    const id = cleanPlayerId(sent[2]);
    if (!id) return problem("That isn't a player ID.", 400);
    const response = await (sent[1] === "asks" ? takeBackAsk : takeBackInvite)(env, me.id, id);
    ring(env, id);
    return response;
  }
  if (one) {
    const id = cleanPlayerId(one[2]);
    if (!id) return problem("That isn't a player ID.", 400);
    const call = `${request.method} ${one[1]}`;
    if (call === "POST asks") {
      const { response, dropped } = await ask(env, me.id, id);
      if (response.ok) for (const player of [id, me.id, ...dropped]) ring(env, player);
      return response;
    }
    const response = await about(call, request, env, me.id, id);
    // What waits for them may have changed; an answered invite goes from our other phones.
    if (response?.ok && ["POST friends", "DELETE friends", "POST blocks", "POST invites"].includes(call)) ring(env, id);
    if (response?.ok && call === "DELETE invites") ring(env, me.id);
    if (response?.ok && call === "DELETE asks") for (const player of [id, me.id]) ring(env, player);
    // The sender hears how the one they asked stands, or that it was a no.
    if (response?.ok && call === "POST invites") ring(env, me.id);
    if (response?.ok && call === "DELETE invites" && declined(request)) ring(env, id);
    if (response) return response;
  }
  return problem("not found", 404);
}

const declined = (request: Request) => new URL(request.url).searchParams.get("declined") === "1";

/** A call about one other player; null when there's no such call. */
async function about(call: string, request: Request, env: Env, me: string, id: string): Promise<Response | null> {
  switch (call) {
    case "POST friends": return addFriend(env, me, id);
    case "PATCH friends": return editFriend(request, env, me, id);
    case "DELETE friends": return removeFriend(env, me, id);
    case "POST blocks": return block(env, me, id);
    case "DELETE blocks": return unblock(env, me, id);
    case "POST invites": return invite(request, env, me, id);
    case "DELETE invites": return clearInvite(env, me, id, declined(request));
    case "DELETE asks": return answerAsk(request, env, me, id);
    case "POST reports": return report(request, env, me, id);
    default: return null;
  }
}

export function profileOf(env: Env, pid: string): Promise<Profile | null> {
  return env.DB.prepare("SELECT p.id, p.name, p.findable, p.avatar, p.gender FROM devices d JOIN profiles p ON p.id = d.profile WHERE d.pid = ?")
    .bind(pid)
    .first<Profile>();
}

/**
 * POST /v1/profile {secret, name?, findable?, avatar?, gender?} → {id, name, findable, avatar, gender, nameRefused?}
 * avatar and gender: "" clears them. A new profile can't be found by name unless it says so.
 * Makes this player's profile, or gets it back (by `pid`, else by `secret`), then saves
 * what was sent. The phone makes the secret and keeps it before calling, so a lost answer
 * is safe to retry.
 */
async function saveProfile(request: Request, env: Env, pid: string): Promise<Response> {
  const body = await readJson(request);
  const secret = string(body, "secret", 43);
  if (!SECRET.test(secret)) throw new BadRequest("bad secret");
  if (body.findable !== undefined && typeof body.findable !== "boolean") throw new BadRequest("bad findable");
  const avatar = choice(body, "avatar", (value) => AVATAR.test(value));
  const gender = choice(body, "gender", (value) => GENDERS.includes(value));
  const hash = toBase64Url(await sha256(utf8(secret)));

  let name = body.name === undefined ? undefined : cleanName(string(body, "name", 200));
  const nameRefused = name !== undefined && (name === "" || isOffensive(name));
  if (nameRefused) name = undefined;

  let me = await profileOf(env, pid);
  if (!me) {
    const known = await env.DB.prepare("SELECT id FROM profiles WHERE secret_hash = ?").bind(hash).first<{ id: string }>();
    const id = known?.id ?? (await freePlayerId(env));
    const link = env.DB.prepare("INSERT INTO devices (pid, profile) SELECT ?, id FROM profiles WHERE secret_hash = ? ON CONFLICT (pid) DO NOTHING").bind(pid, hash);
    if (known) {
      await link.run();
    } else {
      const first = name ?? "Player";
      await env.DB.batch([
        // Another request with the same secret may have made it just now: keep that one.
        env.DB.prepare("INSERT INTO profiles (id, name, name_key, findable, secret_hash, created) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (secret_hash) DO NOTHING")
          .bind(id, first, nameKey(first), Number(body.findable ?? false), hash, Date.now()),
        link,
      ]);
    }
    me = await profileOf(env, pid);
    if (!me) return problem("server error", 500);
  } else {
    // The phone lost its old secret and made a new one, or moved here from another profile
    // (src/links.ts): its secret gets this profile back now, and no longer the other one.
    await env.DB.batch([
      env.DB.prepare("UPDATE profiles SET secret_hash = 'moved:' || lower(hex(randomblob(16))) WHERE secret_hash = ?1 AND id != ?2").bind(hash, me.id),
      env.DB.prepare("UPDATE profiles SET secret_hash = ?1 WHERE id = ?2 AND secret_hash != ?1").bind(hash, me.id),
    ]);
  }

  const next: Profile = {
    id: me.id,
    name: name ?? me.name,
    findable: body.findable === undefined ? me.findable : Number(body.findable),
    avatar: avatar === undefined ? me.avatar : avatar,
    gender: gender === undefined ? me.gender : gender,
  };
  if (next.name !== me.name || next.findable !== me.findable || next.avatar !== me.avatar || next.gender !== me.gender) {
    await env.DB.prepare("UPDATE profiles SET name = ?, name_key = ?, findable = ?, avatar = ?, gender = ? WHERE id = ?")
      .bind(next.name, nameKey(next.name), next.findable, next.avatar, next.gender, me.id)
      .run();
  }
  return json({ ...publicProfile(next), ...(nameRefused ? { nameRefused } : {}) });
}

/** undefined: not sent. null: cleared with "". */
function choice(body: Record<string, unknown>, key: string, isValid: (value: string) => boolean): string | null | undefined {
  const value = body[key];
  if (value === undefined) return undefined;
  if (value === "") return null;
  if (typeof value !== "string" || !isValid(value)) throw new BadRequest(`bad ${key}`);
  return value;
}

/** DELETE /v1/profile: all of it, except other players' reports about it. */
export async function deleteProfile(env: Env, me: string): Promise<Response> {
  const linksGone = await forgetLinks(env, me);
  await env.DB.batch([
    ...linksGone,
    env.DB.prepare("DELETE FROM friends WHERE profile = ?1 OR friend = ?1").bind(me),
    env.DB.prepare("DELETE FROM blocks WHERE profile = ?1 OR blocked = ?1").bind(me),
    env.DB.prepare("DELETE FROM invites WHERE profile = ?1 OR sender = ?1").bind(me),
    env.DB.prepare("DELETE FROM asks WHERE profile = ?1 OR sender = ?1").bind(me),
    env.DB.prepare("DELETE FROM reports WHERE reporter = ?").bind(me),
    // Before `devices`, which says which rows are theirs.
    ...deletePushes(env, me),
    env.DB.prepare("DELETE FROM recent WHERE pid IN (SELECT pid FROM devices WHERE profile = ?1) OR other IN (SELECT pid FROM devices WHERE profile = ?1)").bind(me),
    env.DB.prepare("DELETE FROM devices WHERE profile = ?").bind(me),
    env.DB.prepare("DELETE FROM profiles WHERE id = ?").bind(me),
  ]);
  return json({});
}

/**
 * POST /v1/players/search {query} → {players: [{id, name, avatar, relation}]}
 * An ID finds exactly that player; anything else finds names that start with it. A POST so
 * what people search for isn't in URLs and logs.
 */
async function search(request: Request, env: Env, me: string): Promise<Response> {
  const query = string(await readJson(request), "query", 100);
  if (!(await env.SEARCH_LIMIT.limit({ key: me })).success) return problem("Too many searches. Try again in a minute.", 429);

  const found: Listed[] = [];
  const id = cleanPlayerId(query);
  if (id) {
    const exact = await env.DB.prepare(`SELECT id, name, avatar FROM profiles p WHERE id = ?1 AND id != ?2 AND ${notBlocked("?2", "p.id")}`).bind(id, me).first<Listed>();
    if (exact) found.push(exact);
  }
  const key = nameKey(query);
  if (Array.from(key).length >= MIN_NAME_QUERY) {
    const named = await env.DB.prepare(
      `SELECT id, name, avatar FROM profiles p WHERE findable = 1 AND name_key >= ?1 AND name_key < ?2 AND id != ?3
       AND ${notBlocked("?3", "p.id")} ORDER BY name_key, id LIMIT ?4`,
    )
      .bind(key, key + "\u{10FFFF}", me, MAX_RESULTS)
      .all<Listed>();
    found.push(...named.results.filter((p) => p.id !== id));
  }

  const players = found.slice(0, MAX_RESULTS);
  const relations = new Map<string, Relation>();
  if (players.length > 0) {
    const marks = players.map(() => "?").join(",");
    const rows = await env.DB.prepare(`SELECT friend, state FROM friends WHERE profile = ? AND friend IN (${marks})`)
      .bind(me, ...players.map((p) => p.id))
      .all<{ friend: string; state: Relation }>();
    for (const row of rows.results) relations.set(row.friend, row.state);
  }
  return json({ players: players.map((p) => ({ ...p, relation: relations.get(p.id) ?? "none" })) });
}

/** GET /v1/friends → {friends: [{id, name, avatar, gender, nickname, pinned, state, online, game}]}, requests included. Only friends show as online. */
async function listFriends(env: Env, me: string): Promise<Response> {
  const rows = await env.DB.prepare(
    `SELECT p.id, p.name, p.avatar, CASE WHEN f.state = 'friends' THEN p.gender END AS gender, f.nickname, f.pinned, f.state, p.seen, p.game FROM friends f JOIN profiles p ON p.id = f.friend
     WHERE f.profile = ? ORDER BY f.pinned DESC, p.name_key, p.id`,
  )
    .bind(me)
    .all<Listed & { gender: string | null; nickname: string | null; pinned: number; state: Relation; seen: number; game: string | null }>();
  return json({
    friends: rows.results.map(({ seen, game, ...row }) => {
      const isFriend = row.state === "friends";
      return { ...row, pinned: row.pinned === 1, online: isFriend && isOnline(seen), game: isFriend ? shownGame(game, seen) : null };
    }),
  });
}

/** POST /v1/friends/<ID> → {state}: asks them, or says yes when they asked first. */
async function addFriend(env: Env, me: string, other: string): Promise<Response> {
  if (other === me) return problem("That's your own ID.", 400);
  if (!(await env.FRIEND_LIMIT.limit({ key: me })).success) return problem("Too many requests. Try again in a minute.", 429);

  const relation = () => env.DB.prepare("SELECT state FROM friends WHERE profile = ? AND friend = ?").bind(me, other).first<Relation>("state");
  const now = Date.now();
  let state = await relation();
  if (!state) {
    const them = await env.DB.prepare(`SELECT id FROM profiles WHERE id = ?1 AND ${notBlocked("?1", "?2")}`).bind(other, me).first();
    // The same answer when they blocked us.
    if (!them) return problem("No player has that ID.", 404);
    const sent = await env.DB.prepare("SELECT count(*) AS n FROM friends WHERE profile = ? AND state = 'sent'").bind(me).first<number>("n");
    if (sent! >= MAX_SENT) return problem("You have too many requests waiting for an answer.", 409);
    if (await isFull(env, me)) return problem("Your friends list is full.", 409);
    // If they ask us at the same moment, only the first pair of rows goes in.
    const insert = env.DB.prepare(`INSERT INTO friends (profile, friend, state, since) SELECT ?1, ?2, ?3, ?4 WHERE ${notBlocked("?1", "?2")} ON CONFLICT DO NOTHING`);
    const [asked] = await env.DB.batch([insert.bind(me, other, "sent", now), insert.bind(other, me, "received", now)]);
    if (asked.meta.changes > 0) push(env, other, me, "request", now + REQUEST_PUSH_MS);
    state = await relation();
  }
  if (state === "received") {
    if (await isFull(env, me)) return problem("Your friends list is full.", 409);
    if (await isFull(env, other)) return problem("Their friends list is full.", 409);
    // Only while the request still stands: they may be taking it back right now.
    const accepted = await env.DB.prepare(
      `UPDATE friends SET state = 'friends', since = ?1
       WHERE ((profile = ?2 AND friend = ?3) OR (profile = ?3 AND friend = ?2))
         AND EXISTS (SELECT 1 FROM friends WHERE profile = ?2 AND friend = ?3 AND state = 'received')`,
    )
      .bind(now, me, other)
      .run();
    if (accepted.meta.changes > 0) push(env, other, me, "accepted", now + REQUEST_PUSH_MS);
    state = await relation();
  }
  return state ? json({ state }) : problem("That request was taken back.", 409);
}

async function isFull(env: Env, profile: string): Promise<boolean> {
  const count = await env.DB.prepare("SELECT count(*) AS n FROM friends WHERE profile = ? AND state = 'friends'").bind(profile).first<number>("n");
  return count! >= MAX_FRIENDS;
}

/** PATCH /v1/friends/<ID> {nickname?, pinned?}: only we see these. "" clears a nickname. */
async function editFriend(request: Request, env: Env, me: string, other: string): Promise<Response> {
  const body = await readJson(request);
  if (body.nickname !== undefined && (typeof body.nickname !== "string" || body.nickname.length > 200)) throw new BadRequest("bad nickname");
  if (body.pinned !== undefined && typeof body.pinned !== "boolean") throw new BadRequest("bad pinned");
  const nickname = typeof body.nickname === "string" ? cleanName(body.nickname) || null : null;
  const result = await env.DB.prepare(
    `UPDATE friends SET nickname = CASE WHEN ?1 THEN ?2 ELSE nickname END, pinned = coalesce(?3, pinned)
     WHERE profile = ?4 AND friend = ?5 AND state = 'friends'`,
  )
    .bind(body.nickname === undefined ? 0 : 1, nickname, body.pinned === undefined ? null : Number(body.pinned), me, other)
    .run();
  return result.meta.changes > 0 ? json({}) : problem("You aren't friends.", 404);
}

/** DELETE /v1/friends/<ID>: removes a friend, declines a request, or takes ours back. */
async function removeFriend(env: Env, me: string, other: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM friends WHERE (profile = ?1 AND friend = ?2) OR (profile = ?2 AND friend = ?1)").bind(me, other).run();
  return json({});
}
