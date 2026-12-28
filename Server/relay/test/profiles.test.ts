import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import type { Env } from "../src/env";
import { roomCode } from "../src/matchmaker";
import { cleanName, isOffensive } from "../src/names";
import { cleanPlayerId, freePlayerId, makePlayerId, MAX_FRIENDS, MAX_SENT } from "../src/profiles";
import { MAX_REPORTS_A_DAY } from "../src/safety";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
const base = "https://relay.test";

beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

async function devToken(): Promise<string> {
  const response = await worker().fetch(`${base}/v1/player/dev`, { method: "POST", body: JSON.stringify({ deviceId: crypto.randomUUID() }) });
  return ((await response.json()) as { token: string }).token;
}

const newSecret = () => (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);

class Phone {
  id = "";
  constructor(readonly token: string, readonly secret = newSecret()) {}
  async call(method: string, path: string, body?: unknown): Promise<{ status: number; body: any }> {
    const response = await worker().fetch(base + path, {
      method,
      headers: { Authorization: `Bearer ${this.token}` },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() };
  }
  save(fields: Record<string, unknown> = {}) {
    return this.call("POST", "/v1/profile", { secret: this.secret, ...fields });
  }
  search(query: string) {
    return this.call("POST", "/v1/players/search", { query });
  }
  async friends(): Promise<any[]> {
    return (await this.call("GET", "/v1/friends")).body.friends;
  }
}

async function phone(name: string): Promise<Phone> {
  const p = new Phone(await devToken());
  p.id = (await p.save({ name, findable: true })).body.id;
  return p;
}

let n = 0;
/** A name no other test uses. */
const unique = (prefix: string) => `${prefix}${String.fromCharCode(97 + (n++ % 26))}${n}`;

describe("profiles", () => {
  it("gives new players 6 characters and still finds older players by their 8", async () => {
    const p = await phone(unique("Short"));
    expect(p.id).toHaveLength(6);
    const name = unique("Older");
    await relayEnv.DB.prepare("INSERT INTO profiles (id, name, name_key, findable, secret_hash, created) VALUES ('7KQ4M2XP', ?1, ?1, 0, ?1, 0)").bind(name).run();
    expect((await p.search("7kq4-m2xp")).body.players[0]).toMatchObject({ id: "7KQ4M2XP", name });
    expect((await p.save()).body.id).toBe(p.id);
  });

  it("never gives out an ID that's taken", async () => {
    const taken = (await phone(unique("Taken"))).id;
    const offers = [taken, taken, "HAF648"];
    expect(await freePlayerId(relayEnv, () => offers.shift()!)).toBe("HAF648");
    await expect(freePlayerId(relayEnv, () => taken)).rejects.toThrow();
  });

  it("never gives out a golden ID, and new players get 3 letters then 3 numbers", async () => {
    const offers = ["7KQM2X", "AAA648", "HAF786", "648HAF", "KHE285"];
    expect(await freePlayerId(relayEnv, () => offers.shift()!)).toBe("KHE285");
    await expect(freePlayerId(relayEnv, () => "HAF777")).rejects.toThrow();
    expect((await phone(unique("Plain"))).id).toMatch(/^[A-Z]{3}[2-9]{3}$/);
  });

  it("makes a profile once and keeps its ID through a rename", async () => {
    const p = new Phone(await devToken());
    const made = await p.save({ name: "  Swift   Otter " });
    expect(made.status).toBe(200);
    expect(made.body).toMatchObject({ name: "Swift Otter", findable: false });
    expect(cleanPlayerId(made.body.id)).toBe(made.body.id);
    expect((await p.save()).body).toEqual(made.body);
    expect((await p.save({ name: "Otter" })).body).toMatchObject({ id: made.body.id, name: "Otter" });
  });

  it("gives the profile back after a reinstall, with the secret only", async () => {
    const before = await phone("Keeper");
    const after = new Phone(await devToken(), before.secret);
    expect((await after.save()).body).toMatchObject({ id: before.id, name: "Keeper" });
    const stranger = new Phone(await devToken());
    expect((await stranger.save()).body.id).not.toBe(before.id);
  });

  it("makes one profile when the same phone asks several times at once", async () => {
    const p = new Phone(await devToken());
    const all = await Promise.all([p.save(), p.save(), p.save()]);
    expect(new Set(all.map((r) => r.body.id)).size).toBe(1);
  });

  it("refuses offensive names and keeps the old one", async () => {
    const p = await phone("Nice Name");
    expect((await p.save({ name: "F u c k" })).body).toMatchObject({ name: "Nice Name", nameRefused: true });
    expect(isOffensive("sh1t")).toBe(true);
    for (const fine of ["Scunthorpe", "Dickens", "Rob Itch", "Grape", "محمد", "雪"]) expect(isOffensive(fine), fine).toBe(false);
    expect(cleanName("a\u202Eb\u200B\n c")).toBe("ab c");
  });

  it("saves an avatar and gender, clears them, and shows gender to friends only", async () => {
    const [a, b] = [await phone("Picky"), await phone("Viewer")];
    expect((await a.save({ avatar: "cat", gender: "female" })).body).toMatchObject({ avatar: "cat", gender: "female" });
    expect((await a.save({ name: "Picky2" })).body).toMatchObject({ name: "Picky2", avatar: "cat", gender: "female" });
    expect((await a.save({ avatar: "<b>" })).status).toBe(400);
    expect((await a.save({ gender: "x" })).status).toBe(400);
    expect((await b.search(a.id)).body.players).toEqual([{ id: a.id, name: "Picky2", avatar: "cat", relation: "none" }]);
    await a.call("POST", `/v1/friends/${b.id}`);
    expect((await b.friends())[0]).toMatchObject({ avatar: "cat", gender: null });
    await b.call("POST", `/v1/friends/${a.id}`);
    expect((await b.friends())[0]).toMatchObject({ avatar: "cat", gender: "female" });
    expect((await a.save({ avatar: "", gender: "" })).body).toMatchObject({ avatar: null, gender: null });
  });

  it("needs a sign-in, a good secret and a profile", async () => {
    expect((await new Phone("nope").save()).status).toBe(401);
    expect((await new Phone(await devToken(), "short").save()).status).toBe(400);
    expect((await new Phone(await devToken()).search("anyone")).status).toBe(404);
  });

  it("deletes the profile everywhere", async () => {
    const [a, b] = [await phone(unique("gone")), await phone("Stays")];
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.call("POST", `/v1/friends/${a.id}`);
    expect((await a.call("DELETE", "/v1/profile")).status).toBe(200);
    expect(await b.friends()).toEqual([]);
    expect((await b.search(a.id)).body.players).toEqual([]);
    expect((await a.save()).body.id).not.toBe(a.id);
  });
});

describe("search", () => {
  it("finds one player by ID, however it's typed", async () => {
    const [a, b] = [await phone("Seeker"), await phone("Target")];
    for (const typed of [b.id, `${b.id.slice(0, 4)}-${b.id.slice(4)}`.toLowerCase(), ` ${b.id.slice(0, 4)} ${b.id.slice(4)} `]) {
      expect((await a.search(typed)).body.players).toEqual([{ id: b.id, name: "Target", avatar: null, relation: "none" }]);
    }
  });

  it("finds everyone whose name starts with it, not yourself", async () => {
    const name = unique("Zoë");
    const me = await phone(name);
    const [one, two] = [await phone(name), await phone(name + " Two")];
    await phone("X" + name);
    const found = (await me.search(name.toUpperCase().replace("Ë", "e"))).body.players;
    expect(found.map((p: any) => p.id).sort()).toEqual([one.id, two.id].sort());
    expect(Object.keys(found[0]).sort()).toEqual(["avatar", "id", "name", "relation"]);
  });

  it("hides players who turned finding off, except by ID", async () => {
    const name = unique("hidden");
    const [me, them] = [await phone("Looker"), await phone(name)];
    expect((await them.save({ findable: false })).body.findable).toBe(false);
    expect((await me.search(name)).body.players).toEqual([]);
    expect((await me.search(them.id)).body.players).toHaveLength(1);
  });

  it("treats wildcards as text and wants two characters", async () => {
    const me = await phone("Careful");
    for (const query of ["%%", "__", "c"]) expect((await me.search(query)).body.players).toEqual([]);
  });

  it("limits searches per player", async () => {
    const me = await phone("Hasty");
    const statuses = [];
    for (let i = 0; i < 31; i++) statuses.push((await me.search("zz")).status);
    expect(statuses.at(0)).toBe(200);
    expect(statuses).toContain(429);
  });
});

describe("friends", () => {
  it("asks, accepts, and shows on both sides", async () => {
    const [a, b] = [await phone("Ann"), await phone("Bob")];
    expect((await a.call("POST", `/v1/friends/${b.id}`)).body.state).toBe("sent");
    expect((await a.call("POST", `/v1/friends/${b.id}`)).body.state).toBe("sent");
    expect((await b.friends())[0]).toMatchObject({ id: a.id, name: "Ann", state: "received" });
    expect((await b.search(a.id)).body.players[0].relation).toBe("received");
    expect((await b.call("POST", `/v1/friends/${a.id}`)).body.state).toBe("friends");
    expect((await a.friends())[0]).toMatchObject({ id: b.id, state: "friends" });
  });

  it("makes friends when both ask at once", async () => {
    const [a, b] = [await phone("Left"), await phone("Right")];
    await Promise.all([a.call("POST", `/v1/friends/${b.id}`), b.call("POST", `/v1/friends/${a.id}`)]);
    expect((await a.friends())[0].state).toBe("friends");
    expect((await b.friends())[0].state).toBe("friends");
  });

  it("keeps nicknames and pins to yourself", async () => {
    const [a, b] = [await phone("Ann"), await phone("Bob")];
    expect((await a.call("PATCH", `/v1/friends/${b.id}`, { nickname: "Bobby" })).status).toBe(404);
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.call("POST", `/v1/friends/${a.id}`);
    await a.call("PATCH", `/v1/friends/${b.id}`, { nickname: "Bobby" });
    await a.call("PATCH", `/v1/friends/${b.id}`, { pinned: true });
    expect((await a.friends())[0]).toMatchObject({ nickname: "Bobby", pinned: true });
    expect((await b.friends())[0]).toMatchObject({ nickname: null, pinned: false });
    await a.call("PATCH", `/v1/friends/${b.id}`, { nickname: "" });
    expect((await a.friends())[0]).toMatchObject({ nickname: null, pinned: true });
  });

  it("removes on both sides", async () => {
    const [a, b] = [await phone("Ann"), await phone("Bob")];
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.call("DELETE", `/v1/friends/${a.id}`);
    expect(await a.friends()).toEqual([]);
    expect(await b.friends()).toEqual([]);
  });

  it("refuses yourself, unknown IDs, and too many", async () => {
    const [a, b] = [await phone("Ann"), await phone("Bob")];
    expect((await a.call("POST", `/v1/friends/${a.id}`)).status).toBe(400);
    expect((await a.call("POST", `/v1/friends/${makePlayerId()}`)).status).toBe(404);
    expect((await a.call("POST", "/v1/friends/nope")).status).toBe(400);
    const fill = (state: string, count: number) =>
      relayEnv.DB.batch(
        Array.from({ length: count }, () =>
          relayEnv.DB.prepare("INSERT INTO friends (profile, friend, state, since) VALUES (?, ?, ?, 0)").bind(a.id, makePlayerId(), state),
        ),
      );
    await fill("sent", MAX_SENT);
    expect((await a.call("POST", `/v1/friends/${b.id}`)).status).toBe(409);
    await relayEnv.DB.prepare("DELETE FROM friends WHERE profile = ?").bind(a.id).run();
    await fill("friends", MAX_FRIENDS);
    expect((await a.call("POST", `/v1/friends/${b.id}`)).status).toBe(409);
    await b.call("POST", `/v1/friends/${a.id}`);
    expect((await a.call("POST", `/v1/friends/${b.id}`)).status).toBe(409);
  });
});

describe("recently played, block and report", () => {
  /** Puts phones in one real room, the first as captain. */
  async function play(...phones: Phone[]) {
    const code = roomCode();
    const sockets: WebSocket[] = [];
    for (const [index, p] of phones.entries()) {
      const response = await worker().fetch(`${base}/v1/rooms/${code}?role=${index === 0 ? "host" : "guest"}`, {
        headers: { Upgrade: "websocket", Authorization: `Bearer ${p.token}` },
      });
      expect(response.status).toBe(101);
      response.webSocket!.accept();
      sockets.push(response.webSocket!);
    }
    // Saved after the room has answered.
    const [first, last] = [phones[0], phones.at(-1)!];
    for (let i = 0; i < 50 && !(await recent(last)).some((r) => r.id === first.id); i++) await new Promise((r) => setTimeout(r, 20));
    for (const socket of sockets) socket.close();
  }
  const recent = async (p: Phone): Promise<any[]> => (await p.call("GET", "/v1/recent")).body.players ?? [];
  const ids = (players: any[]) => players.map((p) => p.id).sort();

  it("lists everyone who shared a room, on every side", async () => {
    const [a, b, c, d] = [await phone("Cap"), await phone("One"), await phone("Two"), await phone("Elsewhere")];
    await play(a, b, c);
    expect(ids(await recent(a))).toEqual([b.id, c.id].sort());
    expect(ids(await recent(b))).toEqual([a.id, c.id].sort());
    expect(ids(await recent(c))).toEqual([a.id, b.id].sort());
    expect(await recent(d)).toEqual([]);
    expect((await recent(a))[0]).toMatchObject({ relation: "none", played: expect.any(Number) });
    await a.call("POST", `/v1/friends/${b.id}`);
    expect((await recent(a)).find((p) => p.id === b.id).relation).toBe("sent");
  });

  it("keeps the list when a reinstall gets the profile back, and forgets it on delete", async () => {
    const [a, b] = [await phone("Old"), await phone("Pal")];
    await play(a, b);
    const again = new Phone(await devToken(), a.secret);
    await again.save();
    expect(ids(await recent(again))).toEqual([b.id]);
    await again.call("DELETE", "/v1/profile");
    expect(await recent(b)).toEqual([]);
    const left = await relayEnv.DB.prepare("SELECT count(*) AS n FROM recent r JOIN devices d ON d.pid = r.pid WHERE d.profile = ?").bind(b.id).first<number>("n");
    expect(left).toBe(0);
  });

  it("blocks both ways: no friendship, search or requests, until unblocked", async () => {
    const name = unique("Blocky");
    const [a, b] = [await phone(name + "a"), await phone(name + "b")];
    await play(a, b);
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.call("POST", `/v1/friends/${a.id}`);
    expect((await a.call("POST", `/v1/blocks/${b.id}`)).status).toBe(200);
    for (const [me, them] of [[a, b], [b, a]]) {
      expect(await me.friends()).toEqual([]);
      expect(await recent(me)).toEqual([]);
      expect((await me.search(them.id)).body.players).toEqual([]);
      expect((await me.search(name)).body.players).toEqual([]);
      expect((await me.call("POST", `/v1/friends/${them.id}`)).status).toBe(404);
    }
    expect((await a.call("GET", "/v1/blocks")).body.players).toEqual([{ id: b.id, name: name + "b", avatar: null }]);
    expect((await b.call("GET", "/v1/blocks")).body.players).toEqual([]);
    // The blocked player can't lift it.
    await b.call("DELETE", `/v1/blocks/${a.id}`);
    expect((await b.search(a.id)).body.players).toEqual([]);
    await a.call("DELETE", `/v1/blocks/${b.id}`);
    expect((await b.search(a.id)).body.players).toHaveLength(1);
  });

  it("takes reports only about players we met, one a day each", async () => {
    const [a, b, stranger] = [await phone("Fair"), await phone("Rude"), await phone("Nobody")];
    await play(a, b);
    expect((await a.call("POST", `/v1/reports/${stranger.id}`, { reason: "name" })).status).toBe(403);
    expect((await a.call("POST", `/v1/reports/${b.id}`, { reason: "nonsense" })).status).toBe(400);
    expect((await a.call("POST", `/v1/reports/${b.id}`, { reason: "name" })).status).toBe(200);
    expect((await a.call("POST", `/v1/reports/${b.id}`, { reason: "voice" })).status).toBe(200);
    // Still there after they rename, or delete their profile.
    await b.call("DELETE", "/v1/profile");
    const saved = await relayEnv.DB.prepare("SELECT reporter, reason, reported_name FROM reports WHERE reported = ?").bind(b.id).all();
    expect(saved.results).toEqual([{ reporter: a.id, reason: "voice", reported_name: "Rude" }]);
  });

  it("can still report after blocking, and caps reports a day", async () => {
    const [a, b] = [await phone("Fair"), await phone("Rude")];
    await play(a, b);
    await a.call("POST", `/v1/blocks/${b.id}`);
    expect((await a.call("POST", `/v1/reports/${b.id}`, { reason: "voice" })).status).toBe(200);
    const day = Math.floor(Date.now() / 86_400_000);
    await relayEnv.DB.batch(
      Array.from({ length: MAX_REPORTS_A_DAY }, () =>
        relayEnv.DB.prepare("INSERT INTO reports VALUES (?, ?, ?, 'other', 'x', ?)").bind(a.id, makePlayerId(), day, Date.now()),
      ),
    );
    expect((await a.call("POST", `/v1/reports/${b.id}`, { reason: "voice" })).status).toBe(429);
  });
});

describe("suspended players", () => {
  it("can only delete their profile, and a new one doesn't help", async () => {
    const p = await phone(unique("banned"));
    await relayEnv.DB.prepare("INSERT INTO bans (pid, since) SELECT pid, 0 FROM devices WHERE profile = ?").bind(p.id).run();
    expect((await p.save({ name: "Again" })).status).toBe(403);
    expect((await p.call("GET", "/v1/friends")).status).toBe(403);
    expect((await p.call("DELETE", "/v1/profile")).status).toBe(200);
    expect((await p.save({ name: "Again" })).status).toBe(403);
    // Another phone with the same profile is suspended too.
    const first = await phone(unique("two"));
    const second = new Phone(await devToken(), first.secret);
    await second.save();
    await relayEnv.DB.prepare("INSERT INTO bans (pid, since) SELECT pid, 0 FROM devices WHERE profile = ? LIMIT 1").bind(first.id).run();
    expect([(await first.save()).status, (await second.save()).status]).toEqual([403, 403]);
  });
});

describe("old records", () => {
  it("are forgotten: recently played after 30 days, reports after 90", async () => {
    const { forgetOld } = await import("../src/safety");
    const now = Date.now();
    const days = (n: number) => now - n * 24 * 3600 * 1000;
    const recent = relayEnv.DB.prepare("INSERT INTO recent (pid, other, played) VALUES ('old-test', ?, ?)");
    const report = relayEnv.DB.prepare("INSERT INTO reports VALUES ('old-test', ?, 0, 'name', 'X', ?)");
    await relayEnv.DB.batch([recent.bind("a", days(31)), recent.bind("b", days(29)), report.bind("a", days(91)), report.bind("b", days(89))]);
    await forgetOld(relayEnv, now);
    const left = async (sql: string) => (await relayEnv.DB.prepare(sql).all()).results;
    expect(await left("SELECT other FROM recent WHERE pid = 'old-test'")).toEqual([{ other: "b" }]);
    expect(await left("SELECT reported FROM reports WHERE reporter = 'old-test'")).toEqual([{ reported: "b" }]);
  });
});
