// Players, in the relay's database. The relay reads everything from there on each call, so most
// changes count at once; a phone shows its own new name or ID when it next opens the game.
//
// The game has no passwords. A phone is let in by its own key (`pid`, a row in `devices`), and gets
// its profile back after a reinstall with a secret it keeps (`secret_hash`), or with an account the
// player linked (`links`, the relay's links.ts). So a "password reset" is
// `recover`, onto a new phone, and ending sessions is `signOut` or `unlinkPhone`.

import { appleRevoke } from "../../Server/relay/src/accounts";
import { randomBytes, toBase64Url } from "../../Server/relay/src/bytes";
import { ID_DIGITS, ID_LETTERS, isGoldenId, makePlainId } from "../../Server/relay/src/goldenIds";
import { BadRequest, json, readJson, string } from "../../Server/relay/src/http";
import { cleanName, isOffensive, nameKey } from "../../Server/relay/src/names";
import type { Env as RelayEnv } from "../../Server/relay/src/env";
import { isOnline, ONLINE_MS } from "../../Server/relay/src/online";
import { audit, listAudit } from "./audit";
import type { Admin } from "./auth";
import type { Env } from "./env";

const PAGE = 50;
const NEW_ID = new RegExp(`^[${ID_LETTERS}${ID_DIGITS}]{6}$`);
const AVATAR = /^[a-z]{1,20}$/;
const problem = (error: string, status: number) => json({ error }, {}, status);
const NO_PLAYER = () => problem("No player has that ID.", 404);

/** SQL: the player `p` is suspended, on any phone. */
export const SUSPENDED = "EXISTS (SELECT 1 FROM devices sd JOIN bans sb ON sb.pid = sd.pid WHERE sd.profile = p.id)";
/** SQL: the phones of player ?1. */
const PHONES = "(SELECT pid FROM devices WHERE profile = ?1)";
/** SQL: what the lists and the player's page start with. */
const COLUMNS = `p.id, p.name, p.avatar, p.findable, p.created, p.seen, p.game, ${SUSPENDED} AS suspended,
  (SELECT count(*) FROM devices WHERE profile = p.id) AS phones, (SELECT count(*) FROM reports WHERE reported = p.id) AS reports`;

const cleanId = (text: string) => text.toUpperCase().replace(/[\s-]/g, "");

const FILTERS: Record<string, string> = {
  all: "1",
  online: "p.seen > ?3",
  team: "p.seen > ?3 AND p.game IS NOT NULL",
  suspended: SUSPENDED,
  reported: "p.id IN (SELECT reported FROM reports)",
  nophone: "NOT EXISTS (SELECT 1 FROM devices WHERE profile = p.id)",
};
const SORTS: Record<string, string> = { newest: "p.created DESC, p.id", oldest: "p.created, p.id", name: "p.name_key, p.id" };

interface PlayerRow {
  id: string;
  name: string;
  avatar: string | null;
  findable: number;
  created: number;
  seen: number;
  game: string | null;
  suspended: number;
  phones: number;
  reports: number;
}

/** Online or not, never when: the relay keeps the time to itself, and so do we. */
const shown = ({ seen, game, ...row }: PlayerRow) => ({
  ...row,
  findable: row.findable === 1,
  suspended: row.suspended === 1,
  golden: isGoldenId(row.id),
  online: isOnline(seen),
  game: isOnline(seen) ? game : null,
});

/** ?q= part of a name or an ID, ?filter=, ?sort=, ?page= from 0. Finds players who turned off being found, too. */
export async function listPlayers(env: Env, query: URLSearchParams) {
  const filter = query.get("filter") ?? "all";
  const sort = query.get("sort") ?? "newest";
  if (!Object.hasOwn(FILTERS, filter) || !Object.hasOwn(SORTS, sort)) throw new BadRequest("bad filter");
  const page = Math.min(Math.max(Math.floor(Number(query.get("page")) || 0), 0), 10_000);
  const text = (query.get("q") ?? "").slice(0, 100);
  // "?3 > 0" is always true: every filter takes the same values.
  const where = `(?1 = '' OR instr(p.name_key, ?1) OR (?2 != '' AND instr(p.id, ?2))) AND ${FILTERS[filter]} AND ?3 > 0`;
  const bound = [nameKey(text), cleanId(text), Date.now() - ONLINE_MS];
  const [rows, count] = await env.GAME.batch<PlayerRow & { n: number }>([
    env.GAME.prepare(`SELECT ${COLUMNS} FROM profiles p WHERE ${where} ORDER BY ${SORTS[sort]} LIMIT ${PAGE} OFFSET ?4`).bind(...bound, page * PAGE),
    env.GAME.prepare(`SELECT count(*) AS n FROM profiles p WHERE ${where}`).bind(...bound),
  ]);
  return { players: rows.results.map(shown), total: count.results[0].n, pageSize: PAGE };
}

export async function getPlayer(env: Env, id: string): Promise<Response | object> {
  const [[player, phones, friends, blocks, recent, reports, links], notes, history] = await Promise.all([
    env.GAME.batch<unknown>([
      env.GAME.prepare(`SELECT ${COLUMNS} FROM profiles p WHERE p.id = ?`).bind(id),
      env.GAME.prepare(
        `SELECT d.pid, b.since AS suspended, t.platform, t.invites, t.friends, t.strangers FROM devices d
         LEFT JOIN bans b ON b.pid = d.pid LEFT JOIN push_tokens t ON t.pid = d.pid WHERE d.profile = ?`,
      ).bind(id),
      env.GAME.prepare("SELECT p.id, p.name, p.avatar, f.state, f.since FROM friends f JOIN profiles p ON p.id = f.friend WHERE f.profile = ? ORDER BY f.state, p.name_key").bind(id),
      env.GAME.prepare("SELECT p.id, p.name, p.avatar, b.since FROM blocks b JOIN profiles p ON p.id = b.blocked WHERE b.profile = ? ORDER BY b.since DESC").bind(id),
      env.GAME.prepare(
        `SELECT p.id, p.name, p.avatar, max(r.played) AS played FROM devices m JOIN recent r ON r.pid = m.pid JOIN devices d ON d.pid = r.other
         JOIN profiles p ON p.id = d.profile WHERE m.profile = ?1 AND p.id != ?1 GROUP BY p.id ORDER BY played DESC LIMIT 50`,
      ).bind(id),
      env.GAME.prepare(
        `SELECT r.reporter AS id, p.name, p.avatar, r.reason, r.reported_name, r.created FROM reports r LEFT JOIN profiles p ON p.id = r.reporter
         WHERE r.reported = ? ORDER BY r.created DESC LIMIT 200`,
      ).bind(id),
      env.GAME.prepare("SELECT provider, created AS since FROM links WHERE profile = ? ORDER BY created, provider").bind(id),
    ]),
    env.ADMIN.prepare("SELECT id, text, admin, created FROM notes WHERE player = ? ORDER BY id DESC").bind(id).all(),
    listAudit(env, null, id),
  ]);
  const row = player.results[0] as PlayerRow | undefined;
  if (!row) return NO_PLAYER();
  return {
    ...shown(row),
    phoneList: phones.results,
    links: links.results,
    friends: friends.results,
    blocks: blocks.results,
    recent: recent.results,
    reportList: reports.results,
    notes: notes.results,
    history: history.entries,
  };
}

/** {name?, avatar?, findable?}; avatar "" clears it. The same rules for names as in the game. */
export async function editPlayer(request: Request, env: Env, me: Admin, id: string): Promise<Response> {
  const body = await readJson(request);
  const old = await env.GAME.prepare("SELECT name, avatar, findable FROM profiles WHERE id = ?").bind(id).first<{ name: string; avatar: string | null; findable: number }>();
  if (!old) return NO_PLAYER();
  const next = { ...old };
  if (body.name !== undefined) {
    next.name = cleanName(string(body, "name", 200));
    if (next.name === "") throw new BadRequest("That name is empty.");
    if (isOffensive(next.name)) throw new BadRequest("The game doesn't allow that name.");
  }
  if (body.avatar !== undefined) {
    if (typeof body.avatar !== "string" || (body.avatar !== "" && !AVATAR.test(body.avatar))) throw new BadRequest("That isn't an avatar.");
    next.avatar = body.avatar || null;
  }
  if (body.findable !== undefined) {
    if (typeof body.findable !== "boolean") throw new BadRequest("bad findable");
    next.findable = Number(body.findable);
  }
  const changed = (["name", "avatar", "findable"] as const).filter((key) => next[key] !== old[key]);
  if (changed.length === 0) return json({});
  await env.GAME.prepare("UPDATE profiles SET name = ?, name_key = ?, avatar = ?, findable = ? WHERE id = ?")
    .bind(next.name, nameKey(next.name), next.avatar, next.findable, id)
    .run();
  await audit(env, me.email, "edited player", id, Object.fromEntries(changed.map((key) => [key, { from: old[key], to: next[key] }])));
  return json({});
}

/** Whether `text` can be given out as an ID, and whether it's golden. */
export async function checkId(env: Env, text: string) {
  const id = cleanId(text);
  if (!NEW_ID.test(id)) return { id, valid: false, golden: false, free: false, owner: null, retired: null };
  const owner = await env.GAME.prepare("SELECT id, name FROM profiles WHERE id = ?").bind(id).first<{ id: string; name: string }>();
  // The ID of a profile joined into another: old links to it must not lead to a stranger.
  const retired = await env.GAME.prepare("SELECT joined FROM retired_ids WHERE id = ?").bind(id).first<string>("joined");
  // Reports about a deleted player would become the new one's.
  const left = owner ? null : await env.GAME.prepare("SELECT 1 FROM reports WHERE reported = ? LIMIT 1").bind(id).first();
  return { id, valid: true, golden: isGoldenId(id), free: !owner && !retired && !left, owner, retired };
}

/** Plain IDs nobody has. */
export async function suggestIds(env: Env) {
  const ids = [...new Set(Array.from({ length: 12 }, makePlainId))];
  const checked = await Promise.all(ids.map((id) => checkId(env, id)));
  return { ids: checked.filter((one) => one.free).slice(0, 6).map((one) => one.id) };
}

/** Every column but profiles.id that holds a public player ID. A test fails when the relay's tables change, so this gets looked at. */
export const ID_COLUMNS = [
  ["devices", "profile"],
  ["friends", "profile"],
  ["friends", "friend"],
  ["blocks", "profile"],
  ["blocks", "blocked"],
  ["invites", "profile"],
  ["invites", "sender"],
  ["asks", "profile"],
  ["asks", "sender"],
  ["reports", "reporter"],
  ["reports", "reported"],
  ["pushes", "profile"],
  ["pushes", "sender"],
  ["links", "profile"],
  ["retired_ids", "joined"],
] as const;

/** {id, golden?}: a new public ID; friends, reports and all come along. A golden one only when `golden` says it's meant. */
export async function changeId(request: Request, env: Env, me: Admin, old: string): Promise<Response> {
  const body = await readJson(request);
  const check = await checkId(env, string(body, "id", 20));
  if (!check.valid) throw new BadRequest("An ID is 6 letters and numbers, without I, L, O, 0 and 1.");
  if (check.owner) return problem(check.id === old ? "That's their ID already." : "Another player has that ID.", 409);
  if (check.retired) return problem("That ID belonged to a profile joined into another, and is never given out again.", 409);
  if (!check.free) return problem("That ID was a deleted player's, and reports about them are still kept.", 409);
  if (check.golden && body.golden !== true) return problem("That's a golden ID, kept back for later.", 409);
  if (!(await exists(env, old))) return NO_PLAYER();
  try {
    await env.GAME.batch([
      env.GAME.prepare("UPDATE profiles SET id = ?1 WHERE id = ?2").bind(check.id, old),
      ...ID_COLUMNS.map(([table, column]) => env.GAME.prepare(`UPDATE ${table} SET ${column} = ?1 WHERE ${column} = ?2`).bind(check.id, old)),
    ]);
  } catch (error) {
    if (error instanceof Error && error.message.includes("UNIQUE")) return problem("Another player just got that ID.", 409);
    throw error;
  }
  await env.ADMIN.batch([
    env.ADMIN.prepare("UPDATE notes SET player = ? WHERE player = ?").bind(check.id, old),
    env.ADMIN.prepare("UPDATE OR REPLACE reviews SET player = ? WHERE player = ?").bind(check.id, old),
  ]);
  await audit(env, me.email, "changed ID", check.id, { from: old, to: check.id });
  return json({ id: check.id });
}

const exists = (env: Env, id: string) => env.GAME.prepare("SELECT 1 FROM profiles WHERE id = ?").bind(id).first();
const isSuspended = async (env: Env, id: string) => (await env.GAME.prepare(`SELECT ${SUSPENDED} AS yes FROM profiles p WHERE p.id = ?`).bind(id).first<number>("yes")) === 1;

/** Not the hash of any secret, so the old one no longer gets the profile back. */
const noSecret = () => `none-${toBase64Url(randomBytes(24))}`;

/**
 * Signs every phone out and makes its secret useless. A phone that opens the game after this gets a
 * new, empty profile; `recover` can put this one on it, and so can the player with a linked account.
 */
export async function signOut(env: Env, me: Admin, id: string): Promise<Response> {
  if (!(await exists(env, id))) return NO_PLAYER();
  const results = await env.GAME.batch([
    env.GAME.prepare("UPDATE profiles SET secret_hash = ?2 WHERE id = ?1").bind(id, noSecret()),
    env.GAME.prepare(`DELETE FROM push_tokens WHERE pid IN ${PHONES}`).bind(id),
    env.GAME.prepare("DELETE FROM devices WHERE profile = ?1").bind(id),
  ]);
  await audit(env, me.email, "signed out all phones", id, { phones: results[2].meta.changes });
  return json({});
}

/** One phone. Its secret stops working too; the player's other phones save theirs again when the game opens. */
export async function unlinkPhone(env: Env, me: Admin, id: string, pid: string): Promise<Response> {
  const linked = await env.GAME.prepare("SELECT 1 FROM devices WHERE pid = ? AND profile = ?").bind(pid, id).first();
  if (!linked) return problem("That phone isn't this player's any more.", 404);
  await env.GAME.batch([
    env.GAME.prepare("UPDATE profiles SET secret_hash = ?2 WHERE id = ?1").bind(id, noSecret()),
    env.GAME.prepare("DELETE FROM push_tokens WHERE pid = ?").bind(pid),
    env.GAME.prepare("DELETE FROM devices WHERE pid = ? AND profile = ?").bind(pid, id),
  ]);
  await audit(env, me.email, "signed out a phone", id, { phone: pid });
  return json({});
}

/**
 * {phone, keepOld?}: gives this profile to the phone that now shows the ID `phone`, for a player who
 * lost theirs. The profile that phone has is deleted. The old phones are signed out unless `keepOld`.
 */
export async function recover(request: Request, env: Env, me: Admin, id: string): Promise<Response> {
  const body = await readJson(request);
  const from = cleanId(string(body, "phone", 20));
  const keepOld = body.keepOld === true;
  if (from === id) throw new BadRequest("Enter the ID the new phone shows now, not the one to get back.");
  const phone = await env.GAME.prepare("SELECT secret_hash, (SELECT count(*) FROM devices WHERE profile = p.id) AS phones FROM profiles p WHERE id = ?")
    .bind(from)
    .first<{ secret_hash: string; phones: number }>();
  if (!phone || !(await exists(env, id))) return NO_PLAYER();
  if (phone.phones === 0) return problem("The new phone's ID isn't on any phone.", 409);
  if ((await isSuspended(env, id)) || (await isSuspended(env, from))) return problem("One of them is suspended. End that first.", 409);
  const dropped = await appleLinks(env, from, id);
  await env.GAME.batch([
    ...(keepOld ? [] : [env.GAME.prepare(`DELETE FROM push_tokens WHERE pid IN ${PHONES}`).bind(id), env.GAME.prepare("DELETE FROM devices WHERE profile = ?1").bind(id)]),
    env.GAME.prepare("UPDATE devices SET profile = ? WHERE profile = ?").bind(id, from),
    // Reports about the phone's short-lived profile are about this player.
    env.GAME.prepare("UPDATE OR IGNORE reports SET reported = ? WHERE reported = ?").bind(id, from),
    // Accounts linked on the new phone come along, but one of each kind: this profile's own stays.
    env.GAME.prepare("UPDATE OR IGNORE links SET profile = ? WHERE profile = ?").bind(id, from),
    env.GAME.prepare("INSERT OR IGNORE INTO retired_ids (id, joined, since) VALUES (?, ?, ?)").bind(from, id, Date.now()),
    ...forgetProfile(env, from),
    // The phone's own secret now gets this profile back.
    env.GAME.prepare("UPDATE profiles SET secret_hash = ? WHERE id = ?").bind(phone.secret_hash, id),
  ]);
  await revoke(env, dropped);
  await env.ADMIN.prepare("UPDATE notes SET player = ? WHERE player = ?").bind(id, from).run();
  await audit(env, me.email, "recovered onto a new phone", id, { replaced: from, oldPhonesKept: keepOld });
  return json({});
}

/** The profile and what hangs on its ID, but not its phones. As deleteProfile in the relay's profiles.ts. */
const forgetProfile = (env: Env, id: string) =>
  [
    "DELETE FROM friends WHERE profile = ?1 OR friend = ?1",
    "DELETE FROM blocks WHERE profile = ?1 OR blocked = ?1",
    "DELETE FROM invites WHERE profile = ?1 OR sender = ?1",
    "DELETE FROM asks WHERE profile = ?1 OR sender = ?1",
    "DELETE FROM reports WHERE reporter = ?1",
    "DELETE FROM pushes WHERE profile = ?1 OR sender = ?1",
    "DELETE FROM links WHERE profile = ?1",
    "DELETE FROM profiles WHERE id = ?1",
  ].map((sql) => env.GAME.prepare(sql).bind(id));

/** Sign in with Apple links of `id` that go; those that would move to `heir` don't count. */
async function appleLinks(env: Env, id: string, heir = ""): Promise<string[]> {
  const rows = await env.GAME.prepare(
    `SELECT refresh FROM links WHERE profile = ?1 AND provider = 'apple' AND refresh IS NOT NULL
       AND (?2 = '' OR EXISTS (SELECT 1 FROM links WHERE profile = ?2 AND provider = 'apple'))`,
  )
    .bind(id, heir)
    .all<{ refresh: string }>();
  return rows.results.map((row) => row.refresh);
}

/** Tells Apple, as its rules ask. The change stands even when Apple can't be reached. */
async function revoke(env: Env, refreshes: string[]): Promise<void> {
  // Only the settings that appleRevoke reads.
  const settings = { APP_ID: env.APP_ID, APPLE_SIGNIN_KEY: env.APPLE_SIGNIN_KEY, APPLE_SIGNIN_KEY_ID: env.APPLE_SIGNIN_KEY_ID } as RelayEnv;
  for (const refresh of refreshes) {
    await appleRevoke(settings, refresh).catch((error: unknown) => console.error("apple not told", error instanceof Error ? error.message : "unknown"));
  }
}

/** One linked account: it no longer gets the profile back. */
export async function removeLink(env: Env, me: Admin, id: string, provider: string): Promise<Response> {
  const gone = await env.GAME.prepare("DELETE FROM links WHERE profile = ? AND provider = ? RETURNING refresh").bind(id, provider).first<{ refresh: string | null }>();
  if (!gone) return problem("That account isn't linked any more.", 404);
  if (gone.refresh) await revoke(env, [gone.refresh]);
  await audit(env, me.email, "removed linked account", id, { account: provider });
  return json({});
}

/** As when the player does it in the game: reports about them stay their 90 days, and so do suspensions. */
export async function deletePlayer(env: Env, me: Admin, id: string): Promise<Response> {
  if (!(await exists(env, id))) return NO_PLAYER();
  const apple = await appleLinks(env, id);
  await env.GAME.batch([
    // Before `devices`, which says which rows are theirs.
    env.GAME.prepare(`DELETE FROM push_tokens WHERE pid IN ${PHONES}`).bind(id),
    env.GAME.prepare(`DELETE FROM recent WHERE pid IN ${PHONES} OR other IN ${PHONES}`).bind(id),
    env.GAME.prepare(`DELETE FROM email_codes WHERE pid IN ${PHONES}`).bind(id),
    env.GAME.prepare("DELETE FROM devices WHERE profile = ?1").bind(id),
    ...forgetProfile(env, id),
  ]);
  await revoke(env, apple);
  await env.ADMIN.prepare("DELETE FROM notes WHERE player = ?").bind(id).run();
  await audit(env, me.email, "deleted player", id);
  return json({});
}

/** {reason}: no rooms, friends or profile, on any of their phones. A match they are in goes on. */
export async function suspend(request: Request, env: Env, me: Admin, id: string): Promise<Response> {
  const reason = string(await readJson(request), "reason", 500).trim();
  if (!reason) throw new BadRequest("Say why.");
  if (!(await exists(env, id))) return NO_PLAYER();
  const banned = await env.GAME.prepare("INSERT OR IGNORE INTO bans (pid, since) SELECT pid, ? FROM devices WHERE profile = ?").bind(Date.now(), id).run();
  if (banned.meta.changes === 0) {
    return problem((await isSuspended(env, id)) ? "They are suspended already." : "They have no phone signed in, so there's nothing to suspend.", 409);
  }
  await env.ADMIN.prepare("INSERT INTO notes (player, text, admin, created) VALUES (?, ?, ?, ?)").bind(id, `Suspended: ${reason}`, me.email, Date.now()).run();
  await audit(env, me.email, "suspended player", id);
  return json({});
}

export async function unsuspend(env: Env, me: Admin, id: string): Promise<Response> {
  const lifted = await env.GAME.prepare(`DELETE FROM bans WHERE pid IN ${PHONES}`).bind(id).run();
  if (lifted.meta.changes === 0) return problem("They aren't suspended.", 409);
  await audit(env, me.email, "ended suspension", id);
  return json({});
}

/** Every suspended phone, also of players who deleted their profile since. */
export async function listBans(env: Env) {
  const rows = await env.GAME.prepare(
    "SELECT b.pid, b.since, p.id, p.name, p.avatar FROM bans b LEFT JOIN devices d ON d.pid = b.pid LEFT JOIN profiles p ON p.id = d.profile ORDER BY b.since DESC LIMIT 500",
  ).all();
  return { bans: rows.results };
}

/** For a phone without a profile; a player's go together, with `unsuspend`. */
export async function liftBan(env: Env, me: Admin, pid: string): Promise<Response> {
  const lifted = await env.GAME.prepare("DELETE FROM bans WHERE pid = ?").bind(pid).run();
  if (lifted.meta.changes === 0) return problem("That phone isn't suspended.", 404);
  await audit(env, me.email, "ended a phone's suspension", null, { phone: pid });
  return json({});
}

export async function removeFriend(env: Env, me: Admin, id: string, other: string): Promise<Response> {
  await env.GAME.prepare("DELETE FROM friends WHERE (profile = ?1 AND friend = ?2) OR (profile = ?2 AND friend = ?1)").bind(id, other).run();
  await audit(env, me.email, "removed friend", id, { friend: other });
  return json({});
}

export async function removeBlock(env: Env, me: Admin, id: string, other: string): Promise<Response> {
  await env.GAME.prepare("DELETE FROM blocks WHERE profile = ? AND blocked = ?").bind(id, other).run();
  await audit(env, me.email, "removed block", id, { blocked: other });
  return json({});
}

export async function addNote(request: Request, env: Env, me: Admin, id: string): Promise<Response> {
  const text = string(await readJson(request), "text", 2000).trim();
  if (!text) throw new BadRequest("The note is empty.");
  if (!(await exists(env, id))) return NO_PLAYER();
  await env.ADMIN.prepare("INSERT INTO notes (player, text, admin, created) VALUES (?, ?, ?, ?)").bind(id, text, me.email, Date.now()).run();
  return json({});
}

export async function removeNote(env: Env, me: Admin, id: string, note: string): Promise<Response> {
  const gone = await env.ADMIN.prepare("DELETE FROM notes WHERE id = ? AND player = ?").bind(Number(note), id).run();
  if (gone.meta.changes > 0) await audit(env, me.email, "removed note", id);
  return json({});
}

/** Notes about players who deleted their profile in the game, and reviews of reports that ran out. */
export async function forgetNotes(env: Env): Promise<void> {
  await forgetMissing(env, "notes", "SELECT id FROM profiles WHERE id IN");
  await forgetMissing(env, "reviews", "SELECT DISTINCT reported AS id FROM reports WHERE reported IN");
}

async function forgetMissing(env: Env, table: "notes" | "reviews", known: string): Promise<void> {
  const rows = await env.ADMIN.prepare(`SELECT DISTINCT player FROM ${table}`).all<{ player: string }>();
  const ids = rows.results.map((row) => row.player);
  // D1 takes up to 100 values in one statement.
  for (let i = 0; i < ids.length; i += 90) {
    const some = ids.slice(i, i + 90);
    const there = await env.GAME.prepare(`${known} (${some.map(() => "?").join(",")})`).bind(...some).all<{ id: string }>();
    const gone = some.filter((id) => !there.results.some((row) => row.id === id));
    if (gone.length > 0) await env.ADMIN.batch(gone.map((id) => env.ADMIN.prepare(`DELETE FROM ${table} WHERE player = ?`).bind(id)));
  }
}
