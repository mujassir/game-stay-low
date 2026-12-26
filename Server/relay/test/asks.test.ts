import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import { NO_MS } from "../src/asks";
import type { Env } from "../src/env";
import { BUSY_INVITE_MINUTES, INVITE_MINUTES } from "../src/invites";
import { ONLINE_MS } from "../src/online";
import { forgetOld, recordPlayed } from "../src/safety";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

class Phone {
  id = "";
  token = "";
  async call(method: string, path: string, body?: unknown): Promise<{ status: number; body: any }> {
    const response = await worker().fetch(`https://relay.test${path}`, {
      method,
      headers: { Authorization: `Bearer ${this.token}` },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() };
  }
  ask = (other: Phone) => this.call("POST", `/v1/asks/${other.id}`);
  answer = (other: Phone, answer: string) => this.call("DELETE", `/v1/asks/${other.id}?answer=${answer}`);
  game = (game: string) => this.call("POST", "/v1/game", { game });
  /** Also shows them online. */
  look = async () => (await this.call("GET", "/v1/invites")).body;
  sees = async (list = "friends") => (await this.call("GET", `/v1/${list}`)).body[list === "friends" ? "friends" : "players"][0]?.game;
}

async function phone(name: string): Promise<Phone> {
  const p = new Phone();
  p.token = (await p.call("POST", "/v1/player/dev", { deviceId: crypto.randomUUID() })).body.token;
  const secret = (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);
  p.id = (await p.call("POST", "/v1/profile", { secret, name })).body.id;
  await p.look();
  return p;
}

async function befriend(a: Phone, b: Phone) {
  await a.call("POST", `/v1/friends/${b.id}`);
  await b.call("POST", `/v1/friends/${a.id}`);
}

/** Bo is in a team with a free place; Ana isn't. */
async function pair(): Promise<[Phone, Phone]> {
  const [a, b] = [await phone("Ana"), await phone("Bo")];
  await befriend(a, b);
  await b.game("open");
  return [a, b];
}

const older = (b: Phone, ms: number) => relayEnv.DB.prepare("UPDATE asks SET sent = sent - ? WHERE profile = ?").bind(ms, b.id).run();
const leaves = (p: Phone) => relayEnv.DB.prepare("UPDATE profiles SET seen = seen - ? WHERE id = ?").bind(ONLINE_MS, p.id).run();

describe("who is in a team", () => {
  it("shows to friends while online, as the app says it", async () => {
    const [a, b] = await pair();
    for (const game of ["open", "playing", "full"]) {
      await b.game(game);
      expect(await a.sees()).toBe(game);
    }
    // Someone left: there is a place again.
    await b.game("open");
    expect(await a.sees()).toBe("open");
    expect((await a.ask(b)).status).toBe(200);
    await leaves(b);
    expect(await a.sees()).toBeNull();
    await b.look();
    await b.game("none");
    expect(await a.sees()).toBeNull();
    expect((await b.game("chess")).status).toBe(400);
  });

  it("shows to recent players, not to someone only asked to be friends", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    const pid = (p: Phone) => relayEnv.DB.prepare("SELECT pid FROM devices WHERE profile = ?").bind(p.id).first<string>("pid");
    await b.game("open");
    await a.call("POST", `/v1/friends/${b.id}`);
    expect(await a.sees()).toBeNull();
    expect((await a.ask(b)).status).toBe(403);
    await recordPlayed(relayEnv, (await pid(a))!, [(await pid(b))!]);
    expect(await a.sees("recent")).toBe("open");
    expect((await a.ask(b)).status).toBe(200);
    expect((await b.look()).asks).toMatchObject([{ id: a.id, friend: false }]);
    await b.call("POST", `/v1/blocks/${a.id}`);
    expect((await b.look()).asks).toEqual([]);
    expect((await a.ask(b)).status).toBe(403);
  });
});

describe("asking to join", () => {
  it("reaches them, and a yes is their invite", async () => {
    const [a, b] = await pair();
    await b.call("PATCH", `/v1/friends/${a.id}`, { nickname: "Sis" });
    expect((await a.ask(b)).status).toBe(200);
    expect((await b.look()).asks).toEqual([{ id: a.id, name: "Sis", publicName: "Ana", avatar: null, friend: true }]);
    expect((await a.look()).asked).toEqual([{ id: b.id, status: "asked" }]);
    await b.answer(a, "yes");
    expect((await b.look()).asks).toEqual([]);
    // The place kept for Ana was the last one.
    await b.game("full");
    expect((await a.look()).asked).toEqual([{ id: b.id, status: "accepted" }]);
    await b.call("POST", `/v1/invites/${a.id}`, { code: "ABC234" });
    expect(await a.look()).toMatchObject({ invites: [{ id: b.id, code: "ABC234" }], asked: [] });
  });

  it("says no, which can't be asked away at once", async () => {
    const [a, b] = await pair();
    await a.ask(b);
    await b.answer(a, "no");
    expect((await a.look()).asked).toEqual([{ id: b.id, status: "declined" }]);
    await a.call("DELETE", `/v1/asks/${b.id}/sent`);
    expect((await a.ask(b)).status).toBe(429);
    await older(b, NO_MS);
    expect((await a.ask(b)).status).toBe(200);
    expect((await b.answer(a, "maybe")).status).toBe(400);
  });

  it("needs a team with a place, and hears when that goes", async () => {
    const [a, b] = await pair();
    await b.game("full");
    expect(await a.ask(b)).toEqual({ status: 409, body: { error: "Their team is full now." } });
    await b.game("none");
    expect((await a.ask(b)).body.error).toBe("They aren't in a team any more.");
    await b.game("open");
    await a.ask(b);
    for (const [game, status] of [["playing", "playing"], ["full", "full"], ["none", "gone"], ["open", "asked"]]) {
      await b.game(game);
      expect((await a.look()).asked).toEqual([{ id: b.id, status }]);
    }
    await leaves(b);
    expect((await a.look()).asked).toEqual([{ id: b.id, status: "gone" }]);
  });

  it("is one at a time, and can be taken back", async () => {
    const [a, b] = await pair();
    const c = await phone("Cy");
    await befriend(a, c);
    await c.game("open");
    await a.ask(b);
    await a.ask(c);
    expect((await b.look()).asks).toEqual([]);
    expect((await c.look()).asks).toHaveLength(1);
    await a.call("DELETE", `/v1/asks/${c.id}/sent`);
    expect((await c.look()).asks).toEqual([]);
    expect((await a.look()).asked).toEqual([]);
  });

  it("lasts a few minutes, longer through a match, then has the whole time", async () => {
    const [a, b] = await pair();
    await a.ask(b);
    await b.game("playing");
    await older(b, (INVITE_MINUTES + 1) * 60_000);
    expect((await a.look()).asked).toHaveLength(1);
    expect((await b.look()).asks).toHaveLength(1);
    await b.game("open");
    await older(b, (INVITE_MINUTES - 1) * 60_000);
    expect((await b.look()).asks).toHaveLength(1);
    await older(b, 2 * 60_000);
    expect((await b.look()).asks).toEqual([]);
    expect((await a.look()).asked).toEqual([]);
    await older(b, BUSY_INVITE_MINUTES * 60_000);
    await forgetOld(relayEnv);
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM asks WHERE profile = ?").bind(b.id).first("n")).toBe(0);
  });

  it("goes with the friendship or the profile", async () => {
    for (const end of ["friends", "profile"]) {
      const [a, b] = await pair();
      await a.ask(b);
      if (end === "friends") await b.call("DELETE", `/v1/friends/${a.id}`);
      else await a.call("DELETE", "/v1/profile");
      expect((await b.look()).asks, end).toEqual([]);
    }
  });
});
