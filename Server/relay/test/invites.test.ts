import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import type { Env } from "../src/env";
import { FAST_CHECKS_A_DAY, INVITE_MINUTES, listInvites } from "../src/invites";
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
  invite(other: Phone, code = "ABC234") {
    return this.call("POST", `/v1/invites/${other.id}`, { code });
  }
  async invites(): Promise<any[]> {
    return (await this.call("GET", "/v1/invites")).body.invites;
  }
}

async function phone(name: string): Promise<Phone> {
  const p = new Phone();
  p.token = (await p.call("POST", "/v1/player/dev", { deviceId: crypto.randomUUID() })).body.token;
  const secret = (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);
  p.id = (await p.call("POST", "/v1/profile", { secret, name })).body.id;
  return p;
}

async function friends(): Promise<[Phone, Phone]> {
  const [a, b] = [await phone("Ana"), await phone("Bo")];
  await a.call("POST", `/v1/friends/${b.id}`);
  await b.call("POST", `/v1/friends/${a.id}`);
  return [a, b];
}

describe("game invites", () => {
  it("reaches the friend, by the name they know, and the newest code wins", async () => {
    const [a, b] = await friends();
    expect((await a.invite(b)).status).toBe(200);
    expect(await b.invites()).toEqual([{ id: a.id, name: "Ana", avatar: null, code: "ABC234", friend: true }]);
    expect(await a.invites()).toEqual([]);
    await b.call("PATCH", `/v1/friends/${a.id}`, { nickname: "Sis" });
    await a.invite(b, "XYZ789");
    expect(await b.invites()).toMatchObject([{ name: "Sis", code: "XYZ789" }]);
  });

  it("goes away once answered", async () => {
    const [a, b] = await friends();
    await a.invite(b);
    expect((await b.call("DELETE", `/v1/invites/${a.id}`)).status).toBe(200);
    expect(await b.invites()).toEqual([]);
  });

  it("can be taken back by the sender, leaving the friend's own invite alone", async () => {
    const [a, b] = await friends();
    await a.invite(b);
    await b.invite(a, "XYZ789");
    expect((await a.call("DELETE", `/v1/invites/${b.id}/sent`)).status).toBe(200);
    expect(await b.invites()).toEqual([]);
    expect(await a.invites()).toMatchObject([{ code: "XYZ789" }]);
  });

  it("is not for strangers", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    expect((await a.invite(b)).status).toBe(403);
    // Asked, not answered: still not friends.
    await a.call("POST", `/v1/friends/${b.id}`);
    expect((await a.invite(b)).status).toBe(403);
    expect((await b.invite(a)).status).toBe(403);
    expect(await b.invites()).toEqual([]);
  });

  it("also reaches someone from a recent game, until blocked or 30 days on", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    const pid = (p: Phone) => relayEnv.DB.prepare("SELECT pid FROM devices WHERE profile = ?").bind(p.id).first<string>("pid");
    await recordPlayed(relayEnv, (await pid(a))!, [(await pid(b))!]);
    expect((await a.invite(b)).status).toBe(200);
    expect(await b.invites()).toMatchObject([{ id: a.id, name: "Ana", friend: false }]);
    await b.call("POST", `/v1/blocks/${a.id}`);
    expect(await b.invites()).toEqual([]);
    expect((await a.invite(b)).status).toBe(403);
    expect((await b.invite(a)).status).toBe(403);
    await b.call("DELETE", `/v1/blocks/${a.id}`);
    expect((await a.invite(b)).status).toBe(200);
    await relayEnv.DB.prepare("UPDATE recent SET played = played - ?").bind(31 * 86_400_000).run();
    expect((await a.invite(b)).status).toBe(403);
  });

  it("ends with the friendship, a block or the profile", async () => {
    for (const end of ["friends", "blocks", "profile"]) {
      const [a, b] = await friends();
      await a.invite(b);
      if (end === "friends") await b.call("DELETE", `/v1/friends/${a.id}`);
      if (end === "blocks") await b.call("POST", `/v1/blocks/${a.id}`);
      if (end === "profile") await a.call("DELETE", "/v1/profile");
      expect(await b.invites(), end).toEqual([]);
      if (end !== "profile") expect((await a.invite(b)).status, end).toBe(403);
    }
  });

  it("only counts for a few minutes, and is then forgotten", async () => {
    const [a, b] = await friends();
    await a.invite(b);
    await relayEnv.DB.prepare("UPDATE invites SET sent = sent - ? WHERE profile = ?").bind(INVITE_MINUTES * 60_000 + 1, b.id).run();
    expect(await b.invites()).toEqual([]);
    await forgetOld(relayEnv);
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM invites WHERE profile = ?").bind(b.id).first("n")).toBe(0);
  });

  it("lists friend requests until they are answered or taken back", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    const requests = async () => (await b.call("GET", "/v1/invites")).body.requests;
    expect(await requests()).toEqual([]);
    await a.call("POST", `/v1/friends/${b.id}`);
    expect(await requests()).toEqual([{ id: a.id, name: "Ana", avatar: null }]);
    expect((await a.call("GET", "/v1/invites")).body.requests).toEqual([]);
    await a.call("DELETE", `/v1/friends/${b.id}`);
    expect(await requests()).toEqual([]);
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.call("POST", `/v1/friends/${a.id}`);
    expect(await requests()).toEqual([]);
  });

  it("refuses codes that aren't one, and strangers without a token", async () => {
    const [a, b] = await friends();
    for (const code of ["", "ABC23", "ABC-234", "abc234", "ABO234"]) expect((await a.invite(b, code)).status, code).toBe(400);
    a.token = "nope";
    expect((await a.invite(b)).status).toBe(401);
  });
});

describe("online", () => {
  const seen = async (p: Phone, path: string) => {
    const list = Object.values((await p.call("GET", path)).body)[0] as any[];
    for (const row of list) expect(row).not.toHaveProperty("seen");
    return list.map((row) => row.online);
  };

  it("shows friends while their game asks for invites, and not long after", async () => {
    const [a, b] = await friends();
    expect(await seen(a, "/v1/friends")).toEqual([false]);
    await b.invites();
    expect(await seen(a, "/v1/friends")).toEqual([true]);
    expect(await seen(b, "/v1/friends")).toEqual([false]);
    await relayEnv.DB.prepare("UPDATE profiles SET seen = seen - ? WHERE id = ?").bind(ONLINE_MS, b.id).run();
    expect(await seen(a, "/v1/friends")).toEqual([false]);
    await b.invites();
    expect(await seen(a, "/v1/friends")).toEqual([true]);
  });

  it("isn't shown for a request, but is for a recently played player until blocked", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    await a.call("POST", `/v1/friends/${b.id}`);
    await b.invites();
    expect(await seen(a, "/v1/friends")).toEqual([false]);
    const pid = (p: Phone) => relayEnv.DB.prepare("SELECT pid FROM devices WHERE profile = ?").bind(p.id).first<string>("pid");
    await recordPlayed(relayEnv, (await pid(a))!, [(await pid(b))!]);
    expect(await seen(a, "/v1/recent")).toEqual([true]);
    await b.call("POST", `/v1/blocks/${a.id}`);
    expect(await seen(a, "/v1/recent")).toEqual([]);
  });
});

describe("how often to ask", () => {
  const DAY = 86_400_000;
  const slow = async (now: number, counts = false) => ((await (await listInvites(relayEnv, "NOBODY22", now, counts)).json()) as { slow: boolean }).slow;

  it("slows down past the day's limit, and is quick again the next day", async () => {
    const day = 30_000;
    await relayEnv.DB.prepare("INSERT INTO checks (day, count) VALUES (?, ?)").bind(day, FAST_CHECKS_A_DAY - 20).run();
    expect(await slow(day * DAY)).toBe(false);
    // One in twenty writes, for all twenty.
    await slow(day * DAY + 1, true);
    expect(await slow(day * DAY + 2)).toBe(true);
    expect(await slow((day + 1) * DAY)).toBe(false);
  });

  it("counts from nothing, and old days are forgotten", async () => {
    const day = 40_000;
    await slow(day * DAY, true);
    await slow(day * DAY, true);
    const count = () => relayEnv.DB.prepare("SELECT count FROM checks WHERE day = ?").bind(day).first("count");
    expect(await count()).toBe(40);
    await forgetOld(relayEnv, (day + 31) * DAY);
    expect(await count()).toBe(null);
  });
});
