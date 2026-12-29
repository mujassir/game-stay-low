import { applyD1Migrations, createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env as testEnv } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import relayInvites from "../../Server/relay/src/invites.ts?raw";
import type { Env } from "../worker/env";
import worker from "../worker/index";
import { FAST_CHECKS_A_DAY } from "../worker/limits";
import { ID_COLUMNS } from "../worker/players";
import type { Role } from "../worker/roles";

type Migrations = Parameters<typeof applyD1Migrations>[1];
const bound = testEnv as unknown as Env & { ADMIN_MIGRATIONS: Migrations; GAME_MIGRATIONS: Migrations };
const mails: { to: string; text: string }[] = [];
let allowLogin = true;
const env: Env = {
  ...bound,
  ADMIN: bound.ADMIN,
  GAME: bound.GAME,
  EMAIL: { send: async (mail: { to: string; text: string }) => void mails.push(mail) } as unknown as SendEmail,
  LOGIN_LIMIT: { limit: async () => ({ success: allowLogin }) },
};
const base = "https://admin.test";

async function call(method: string, path: string, body?: unknown, cookie = "", origin: string | null = base) {
  const ctx = createExecutionContext();
  const headers = new Headers({ Cookie: cookie });
  if (origin) headers.set("Origin", origin);
  const request = new Request(`${base}/admin/api/${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const response = await worker.fetch(request, env, ctx);
  await waitOnExecutionContext(ctx);
  return { status: response.status, body: (await response.json()) as any, cookie: response.headers.get("Set-Cookie")?.split(";")[0] ?? "", headers: response.headers };
}

let n = 0;
async function addAdmin(role: Role): Promise<string> {
  const email = `${role}${n++}@example.com`;
  await env.ADMIN.prepare("INSERT INTO admins (email, role, created) VALUES (?, ?, 0)").bind(email, role).run();
  return email;
}
const lastCode = () => /is (\d{6})\./.exec(mails.at(-1)!.text)![1];
async function signIn(email: string): Promise<string> {
  const { body } = await call("POST", "login", { email });
  return (await call("POST", "verify", { request: body.request, code: lastCode() })).cookie;
}
const as = async (role: Role) => {
  const cookie = await signIn(await addAdmin(role));
  return (method: string, path: string, body?: unknown) => call(method, path, body, cookie);
};

let ids = 0;
const newId = () => {
  const letters = "ABCDEFGHJKMNPQRSTUVWXYZ";
  ids++;
  return `K${letters[Math.floor(ids / 23) % 23]}${letters[ids % 23]}648`;
};
/** A player with one phone. */
async function player(name = "Otter") {
  const id = newId();
  const pid = `pid-${id}`;
  await env.GAME.batch([
    env.GAME.prepare("INSERT INTO profiles (id, name, name_key, secret_hash, created) VALUES (?, ?, ?, ?, ?)").bind(id, name, name.toLowerCase(), `hash-${id}`, Date.now()),
    env.GAME.prepare("INSERT INTO devices (pid, profile) VALUES (?, ?)").bind(pid, id),
    env.GAME.prepare("INSERT INTO push_tokens VALUES (?, 'apns', ?, 1, 1, 1, ?)").bind(pid, `token-${id}`, Date.now()),
  ]);
  return { id, pid };
}
const befriend = (a: string, b: string) =>
  env.GAME.prepare("INSERT INTO friends (profile, friend, state, since) VALUES (?1, ?2, 'friends', 0), (?2, ?1, 'friends', 0)").bind(a, b).run();
const report = (reporter: string, about: string, created = Date.now()) =>
  env.GAME.prepare("INSERT INTO reports VALUES (?, ?, ?, 'voice', 'Then', ?)").bind(reporter, about, Math.floor(created / 86_400_000), created).run();
const one = <T>(sql: string, ...values: unknown[]) => env.GAME.prepare(sql).bind(...values).first<T>();

beforeAll(async () => {
  await applyD1Migrations(env.ADMIN, bound.ADMIN_MIGRATIONS);
  await applyD1Migrations(env.GAME, bound.GAME_MIGRATIONS);
});

describe("signing in", () => {
  it("mails a code that works once, in a session that ends at sign out", async () => {
    const email = await addAdmin("viewer");
    const { body } = await call("POST", "login", { email: ` ${email.toUpperCase()} ` });
    expect(mails.at(-1)!.to).toBe(email);
    const code = lastCode();
    const first = await call("POST", "verify", { request: body.request, code });
    expect(first.headers.get("Set-Cookie")).toMatch(/Path=\/admin;.*HttpOnly; Secure; SameSite=Strict/);
    expect((await call("GET", "me", undefined, first.cookie)).body).toEqual({ email, role: "viewer" });
    expect((await call("POST", "verify", { request: body.request, code })).status).toBe(401);
    await call("POST", "logout", undefined, first.cookie);
    expect((await call("GET", "me", undefined, first.cookie)).status).toBe(401);
  });

  it("answers a stranger the same, without a mail", async () => {
    const before = mails.length;
    const stranger = await call("POST", "login", { email: "stranger@example.com" });
    expect(stranger.status).toBe(200);
    expect(stranger.body.request).toHaveLength(32);
    expect(mails).toHaveLength(before);
  });

  it("gives up after five wrong codes, even for the right one", async () => {
    const { body } = await call("POST", "login", { email: await addAdmin("viewer") });
    const code = lastCode();
    const wrong = code === "000000" ? "111111" : "000000";
    for (let i = 0; i < 5; i++) expect((await call("POST", "verify", { request: body.request, code: wrong })).status).toBe(401);
    expect((await call("POST", "verify", { request: body.request, code })).status).toBe(401);
  });

  it("refuses old codes, a code from another browser, and too many tries", async () => {
    const email = await addAdmin("viewer");
    const { body } = await call("POST", "login", { email });
    const code = lastCode();
    const other = await call("POST", "login", { email: "stranger@example.com" });
    expect((await call("POST", "verify", { request: other.body.request, code })).status).toBe(401);
    await env.ADMIN.prepare("UPDATE login_codes SET created = created - 601000 WHERE email = ?").bind(email).run();
    expect((await call("POST", "verify", { request: body.request, code })).status).toBe(401);
    allowLogin = false;
    expect((await call("POST", "login", { email })).status).toBe(429);
    allowLogin = true;
  });

  it("mails at most six codes an hour", async () => {
    const email = await addAdmin("viewer");
    const before = mails.length;
    for (let i = 0; i < 8; i++) await call("POST", "login", { email });
    expect(mails.length - before).toBe(6);
  });

  it("ends idle sessions, and those of removed admins at once", async () => {
    const email = await addAdmin("viewer");
    const cookie = await signIn(email);
    await env.ADMIN.prepare("UPDATE sessions SET used = used - 86400001 WHERE email = ?").bind(email).run();
    expect((await call("GET", "me", undefined, cookie)).status).toBe(401);
    const second = await signIn(email);
    await env.ADMIN.prepare("DELETE FROM admins WHERE email = ?").bind(email).run();
    expect((await call("GET", "me", undefined, second)).status).toBe(401);
  });
});

describe("permissions", () => {
  it("needs a session, and our own page for changes", async () => {
    expect((await call("GET", "players")).status).toBe(401);
    const { id } = await player();
    const cookie = await signIn(await addAdmin("system_admin"));
    for (const origin of [null, "https://evil.example"]) expect((await call("DELETE", `players/${id}`, undefined, cookie, origin)).status).toBe(403);
    expect(await one("SELECT 1 FROM profiles WHERE id = ?", id)).not.toBeNull();
  });

  it("lets each role do its part only", async () => {
    const { id } = await player();
    const tries: [string, string, unknown][] = [["PATCH", `players/${id}`, { name: "New" }], ["POST", `players/${id}/signout`, undefined], ["GET", "team", undefined]];
    const expected: Record<Role, number[]> = { viewer: [403, 403, 403], moderator: [200, 403, 403], admin: [200, 200, 403], system_admin: [200, 200, 200] };
    for (const [role, statuses] of Object.entries(expected) as [Role, number[]][]) {
      const me = await as(role);
      expect((await me("GET", "players")).status).toBe(200);
      for (const [i, [method, path, body]] of tries.entries()) expect((await me(method, path, body)).status, `${role} ${path}`).toBe(statuses[i]);
    }
  });
});

describe("players", () => {
  it("finds players by part of a name or ID, and by filter", async () => {
    const me = await as("viewer");
    const { id, pid } = await player("Zebrafish");
    const found = async (query: string) => (await me("GET", `players?${query}`)).body.players.map((p: { id: string }) => p.id);
    expect(await found("q=brafi")).toEqual([id]);
    expect(await found(`q=${id.slice(0, 3)}-${id.slice(3)}`)).toEqual([id]);
    expect(await found("q=zebra&filter=suspended")).toEqual([]);
    await env.GAME.prepare("INSERT INTO bans VALUES (?, 0)").bind(pid).run();
    expect(await found("q=zebra&filter=suspended")).toEqual([id]);
    expect(await found("q=zebra&filter=online")).toEqual([]);
    await env.GAME.prepare("UPDATE profiles SET seen = ?, game = 'open' WHERE id = ?").bind(Date.now(), id).run();
    expect(await found("q=zebra&filter=team&sort=name")).toEqual([id]);
    expect((await me("GET", "players?filter=constructor")).status).toBe(400);
  });

  it("changes a name by the game's rules and writes it down", async () => {
    const me = await as("moderator");
    const { id } = await player("Before");
    expect((await me("PATCH", `players/${id}`, { name: "Hitler" })).status).toBe(400);
    expect((await me("PATCH", `players/${id}`, { name: " José  B ", avatar: "cat", findable: false })).status).toBe(200);
    expect(await one("SELECT name, name_key, avatar, findable FROM profiles WHERE id = ?", id)).toEqual({ name: "José B", name_key: "jose b", avatar: "cat", findable: 0 });
    const { body } = await me("GET", `players/${id}`);
    expect(body.history[0]).toMatchObject({ action: "edited player", details: { name: { from: "Before", to: "José B" } } });
  });

  it("never shows when a player was last there, or their push token", async () => {
    const me = await as("viewer");
    const { id } = await player();
    const text = JSON.stringify((await me("GET", `players/${id}`)).body);
    expect(text).not.toContain("seen");
    expect(text).not.toContain(`token-${id}`);
    expect(text).not.toContain(`hash-${id}`);
  });

  it("changes an ID everywhere, and keeps golden and taken ones back", async () => {
    const me = await as("admin");
    const [a, b] = [await player(), await player()];
    await befriend(a.id, b.id);
    await report(b.id, a.id);
    await me("POST", `players/${a.id}/notes`, { text: "hello" });
    expect((await me("POST", `players/${a.id}/id`, { id: b.id })).status).toBe(409);
    expect((await me("POST", `players/${a.id}/id`, { id: "AAA-777" })).status).toBe(409);
    expect((await me("POST", `players/${a.id}/id`, { id: "AB0123" })).status).toBe(400);
    expect((await me("POST", `players/${a.id}/id`, { id: "aaa-777", golden: true })).body.id).toBe("AAA777");
    expect((await me("GET", `players/${a.id}`)).status).toBe(404);
    const { body } = await me("GET", "players/AAA777");
    expect(body).toMatchObject({ golden: true, phones: 1, friends: [{ id: b.id }], reportList: [{ id: b.id }], notes: [{ text: "hello" }] });
    expect((await me("GET", `players/${b.id}`)).body.friends).toMatchObject([{ id: "AAA777" }]);
  });

  it("doesn't hand out the ID of a deleted player with reports", async () => {
    const me = await as("admin");
    const [gone, other] = [await player(), await player()];
    await report(other.id, gone.id);
    await me("DELETE", `players/${gone.id}`);
    expect((await me("GET", `ids/check/${gone.id}`)).body).toMatchObject({ free: false, owner: null });
    expect((await me("POST", `players/${other.id}/id`, { id: gone.id })).status).toBe(409);
  });

  it("knows every column of the relay that holds a player ID", async () => {
    // A new table or column in the relay: add it to ID_COLUMNS, forgetProfile and here if it holds a player ID.
    const tables = await env.GAME.prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE '\\_%' ESCAPE '\\' AND name NOT LIKE 'sqlite%' AND name != 'd1_migrations' ORDER BY name").all<{ name: string }>();
    expect(tables.results.map((t) => t.name)).toEqual(["asks", "bans", "blocks", "checks", "devices", "email_codes", "friends", "invites", "links", "profiles", "push_passes", "push_tokens", "pushes", "recent", "reports", "retired_ids"]);
    const holds = ["profile", "friend", "blocked", "sender", "reporter", "reported", "joined"];
    const found: string[] = [];
    for (const { name } of tables.results) {
      const columns = await env.GAME.prepare(`SELECT name FROM pragma_table_info('${name}')`).all<{ name: string }>();
      found.push(...columns.results.filter((c) => holds.includes(c.name)).map((c) => `${name}.${c.name}`));
    }
    expect(found.sort()).toEqual(ID_COLUMNS.map((pair) => pair.join(".")).sort());
  });

  it("signs out every phone and makes the old secret useless", async () => {
    const me = await as("admin");
    const { id, pid } = await player();
    await me("POST", `players/${id}/signout`);
    expect(await one("SELECT 1 FROM devices WHERE pid = ?", pid)).toBeNull();
    expect(await one("SELECT 1 FROM push_tokens WHERE pid = ?", pid)).toBeNull();
    expect(await one("SELECT 1 FROM profiles WHERE secret_hash = ?", `hash-${id}`)).toBeNull();
    expect((await me("GET", `players/${id}`)).status).toBe(200);
  });

  it("puts a lost profile on a new phone", async () => {
    const me = await as("admin");
    const [lost, fresh, friend] = [await player("Lost"), await player("Player"), await player()];
    await befriend(lost.id, friend.id);
    expect((await me("POST", `players/${lost.id}/recover`, { phone: lost.id })).status).toBe(400);
    expect((await me("POST", `players/${lost.id}/recover`, { phone: fresh.id })).status).toBe(200);
    const { body } = await me("GET", `players/${lost.id}`);
    expect(body).toMatchObject({ name: "Lost", friends: [{ id: friend.id }] });
    expect(body.phoneList.map((p: { pid: string }) => p.pid)).toEqual([fresh.pid]);
    expect(await one("SELECT secret_hash FROM profiles WHERE id = ?", lost.id)).toEqual({ secret_hash: `hash-${fresh.id}` });
    expect((await me("GET", `players/${fresh.id}`)).status).toBe(404);
  });

  it("takes linked accounts along: to a new ID, on recovery, and away on delete", async () => {
    const me = await as("admin");
    const [lost, fresh] = [await player(), await player()];
    const link = (provider: string, id: string) => env.GAME.prepare("INSERT INTO links VALUES (?1, ?1 || ?2, ?2, NULL, 0)").bind(provider, id).run();
    await link("email", lost.id);
    await link("email", fresh.id);
    await link("google", fresh.id);
    await me("POST", `players/${lost.id}/recover`, { phone: fresh.id });
    const accounts = async (id: string) => (await env.GAME.prepare("SELECT account FROM links WHERE profile = ? ORDER BY account").bind(id).all<{ account: string }>()).results.map((row) => row.account);
    expect(await accounts(lost.id)).toEqual([`email${lost.id}`, `google${fresh.id}`]);
    expect(await accounts(fresh.id)).toEqual([]);
    // The ID that went is never given out again, and follows the profile's own ID.
    expect((await me("GET", `ids/check/${fresh.id}`)).body).toMatchObject({ free: false, retired: lost.id });
    expect((await me("POST", `players/${lost.id}/id`, { id: fresh.id })).status).toBe(409);
    expect((await me("POST", `players/${lost.id}/id`, { id: "ACE365", golden: true })).status).toBe(200);
    expect((await me("GET", `ids/check/${fresh.id}`)).body.retired).toBe("ACE365");
    expect((await me("GET", "players/ACE365")).body.links.map((l: { provider: string }) => l.provider)).toEqual(["email", "google"]);
    expect((await me("DELETE", "players/ACE365/links/google")).status).toBe(200);
    expect((await me("DELETE", "players/ACE365/links/google")).status).toBe(404);
    await me("DELETE", "players/ACE365");
    expect(await accounts("ACE365")).toEqual([]);
  });

  it("doesn't recover onto or from a suspended phone", async () => {
    const me = await as("admin");
    const [lost, fresh] = [await player(), await player()];
    await me("POST", `players/${fresh.id}/suspend`, { reason: "cheating" });
    expect((await me("POST", `players/${lost.id}/recover`, { phone: fresh.id })).status).toBe(409);
    expect((await me("GET", `players/${fresh.id}`)).status).toBe(200);
  });

  it("suspends all phones, says why, and ends it", async () => {
    const me = await as("moderator");
    const { id, pid } = await player();
    expect((await me("POST", `players/${id}/suspend`, { reason: "  " })).status).toBe(400);
    expect((await me("POST", `players/${id}/suspend`, { reason: "voice" })).status).toBe(200);
    expect((await me("POST", `players/${id}/suspend`, { reason: "voice" })).status).toBe(409);
    expect((await me("GET", `players/${id}`)).body).toMatchObject({ suspended: true, notes: [{ text: "Suspended: voice" }] });
    expect((await me("GET", "bans")).body.bans).toContainEqual(expect.objectContaining({ pid, id }));
    expect((await me("POST", `players/${id}/unsuspend`)).status).toBe(200);
    expect(await one("SELECT 1 FROM bans WHERE pid = ?", pid)).toBeNull();
  });

  it("deletes a player but keeps reports about them and their suspension", async () => {
    const me = await as("admin");
    const [bad, other] = [await player(), await player()];
    await befriend(bad.id, other.id);
    await report(other.id, bad.id);
    await me("POST", `players/${bad.id}/suspend`, { reason: "cheating" });
    expect((await me("DELETE", `players/${bad.id}`)).status).toBe(200);
    expect((await me("GET", `players/${other.id}`)).body.friends).toEqual([]);
    expect(await one("SELECT 1 FROM reports WHERE reported = ?", bad.id)).not.toBeNull();
    expect((await me("GET", "bans")).body.bans).toContainEqual(expect.objectContaining({ pid: bad.pid, id: null }));
    expect((await me("DELETE", `bans/${bad.pid}`)).status).toBe(200);
  });
});

describe("reports", () => {
  it("closes with a review and opens again with a new report", async () => {
    const me = await as("moderator");
    const [bad, a, b] = [await player(), await player(), await player()];
    const mine = async (all = "") => (await me("GET", `reports${all}`)).body.players.find((p: { id: string }) => p.id === bad.id);
    await report(a.id, bad.id, Date.now() - 1000);
    expect(await mine()).toMatchObject({ reporters: 1, reasons: { voice: 1, name: 0 }, open: true });
    await me("POST", `reports/${bad.id}/review`);
    expect(await mine()).toBeUndefined();
    expect(await mine("?all=1")).toMatchObject({ open: false });
    await report(b.id, bad.id, Date.now() + 1000);
    expect(await mine()).toMatchObject({ reporters: 2, open: true });
  });
});

describe("team", () => {
  it("adds, changes and removes admins, but never yourself", async () => {
    const email = await addAdmin("system_admin");
    const cookie = await signIn(email);
    const me = (method: string, path: string, body?: unknown) => call(method, path, body, cookie);
    expect((await me("POST", "team", { email: "New@Example.com", role: "viewer" })).status).toBe(200);
    expect((await me("POST", "team", { email: "new@example.com", role: "viewer" })).status).toBe(409);
    expect((await me("PATCH", "team/new%40example.com", { role: "boss" })).status).toBe(400);
    expect((await me("PATCH", "team/new%40example.com", { role: "admin" })).status).toBe(200);
    expect((await me("PATCH", `team/${email}`, { role: "viewer" })).status).toBe(409);
    expect((await me("DELETE", `team/${email}`)).status).toBe(409);
    expect((await me("DELETE", "team/new%40example.com")).status).toBe(200);
    expect((await me("GET", "audit")).body.entries[0]).toMatchObject({ admin: email, action: "removed admin", target: "new@example.com" });
  });

  it("ends another admin's session", async () => {
    const me = await as("system_admin");
    const email = await addAdmin("viewer");
    const cookie = await signIn(email);
    const { id } = (await me("GET", "sessions")).body.sessions.find((s: { email: string }) => s.email === email);
    expect((await me("DELETE", `sessions/${id}`)).status).toBe(200);
    expect((await call("GET", "me", undefined, cookie)).status).toBe(401);
  });
});

describe("the rest", () => {
  it("counts for the dashboard", async () => {
    const me = await as("viewer");
    await player();
    const { body } = await me("GET", "stats");
    expect(body.new_players).toHaveLength(30);
    expect(body.new_players.at(-1).n).toBe(body.new_today);
    expect(body.players).toBeGreaterThan(0);
  });

  it("suggests plain, free IDs", async () => {
    const { body } = await (await as("viewer"))("GET", "ids/suggest");
    expect(body.ids).toHaveLength(6);
    for (const id of body.ids) expect(id).toMatch(/^[A-Z]{3}[2-9]{3}$/);
  });

  it("forgets notes about players who are gone", async () => {
    const me = await as("moderator");
    const [kept, gone] = [await player(), await player()];
    for (const { id } of [kept, gone]) await me("POST", `players/${id}/notes`, { text: "note" });
    await env.GAME.prepare("DELETE FROM profiles WHERE id = ?").bind(gone.id).run();
    await worker.scheduled({} as ScheduledController, env);
    const left = await env.ADMIN.prepare("SELECT player FROM notes WHERE player IN (?, ?)").bind(kept.id, gone.id).all();
    expect(left.results).toEqual([{ player: kept.id }]);
  });

  it("uses the relay's limit of invite checks", () => {
    expect(relayInvites).toContain(`FAST_CHECKS_A_DAY = ${FAST_CHECKS_A_DAY.toLocaleString("en-US").replace(",", "_")};`);
  });
});
