import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import type { Env } from "../src/env";
import { INVITE_MINUTES } from "../src/invites";
import { MAX_AN_HOUR, TOKEN_DAYS, sendPush } from "../src/push";
import { forgetOld, recordPlayed } from "../src/safety";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };

beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

interface Sent {
  url: string;
  headers: Headers;
  body: any;
}

/** What Apple and Google were asked to show, and their answers. */
let sent: Sent[] = [];
let answer: (url: string) => Response = () => new Response("{}");

const outside = async (input: RequestInfo | URL, init?: RequestInit) => {
  const url = String(input);
  if (url.includes("oauth2")) return Response.json({ access_token: "access", expires_in: 3600 });
  sent.push({ url, headers: new Headers(init?.headers), body: JSON.parse(String(init?.body)) });
  return answer(url);
};

beforeEach(() => {
  sent = [];
  answer = () => new Response("{}");
  vi.spyOn(globalThis, "fetch").mockImplementation(outside);
});
afterEach(() => vi.restoreAllMocks());

const settle = () => new Promise((resolve) => setTimeout(resolve, 150));
const appleToken = () => (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "");
const ALL = { invites: true, friends: true, strangers: true };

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
  listen(wants: Partial<typeof ALL> = {}, platform = "apns", token = appleToken()) {
    return this.call("PUT", "/v1/push", { platform, token, ...ALL, ...wants });
  }
  pid = async () => (await relayEnv.DB.prepare("SELECT pid FROM devices WHERE profile = ?").bind(this.id).first<string>("pid"))!;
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

const invite = (from: Phone, to: Phone, code = "ABC234") => from.call("POST", `/v1/invites/${to.id}`, { code });
const tokens = (p: Phone) => relayEnv.DB.prepare("SELECT count(*) AS n FROM push_tokens t JOIN devices d ON d.pid = t.pid WHERE d.profile = ?").bind(p.id).first<number>("n");
/** As if this long went by since the last notification. */
const later = (ms: number) => relayEnv.DB.prepare("UPDATE pushes SET sent = sent - ?").bind(ms).run();

describe("push notifications", () => {
  it("tells an iPhone of a friend's invite, until the invite runs out", async () => {
    const [a, b] = await friends();
    await b.call("PATCH", `/v1/friends/${a.id}`, { nickname: "Sis" });
    const token = appleToken();
    expect((await b.listen({}, "apns", token)).status).toBe(200);
    const before = Date.now();
    expect((await invite(a, b)).status).toBe(200);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const [{ url, headers, body }] = sent;
    expect(url).toBe(`https://api.push.apple.com/3/device/${token}`);
    expect(headers.get("apns-topic")).toBe("com.mujassir.staylow");
    expect(headers.get("apns-push-type")).toBe("alert");
    expect(headers.get("apns-priority")).toBe("10");
    expect(headers.get("apns-collapse-id")).toBe(`invite-${a.id}`);
    expect(Math.abs(Number(headers.get("apns-expiration")) - (before / 1000 + INVITE_MINUTES * 60))).toBeLessThan(5);
    expect(body.aps.alert.title).toBe("Sis invites you to play");
    expect(body).toMatchObject({ kind: "invite", from: a.id, name: "Sis" });
    // The code stays on the relay: the app asks for it.
    expect(JSON.stringify(body)).not.toContain("ABC234");
  });

  it("signs in to Apple with one pass for everyone", async () => {
    const [a, b] = await friends();
    await b.listen();
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    await later(61_000);
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(2));
    const pass = sent[0].headers.get("authorization")!;
    expect(sent[1].headers.get("authorization")).toBe(pass);
    const [header, claims] = pass.slice("bearer ".length).split(".").map((part) => {
      try {
        return JSON.parse(atob(part.replace(/-/g, "+").replace(/_/g, "/")));
      } catch {
        return null;
      }
    });
    expect(header).toEqual({ alg: "ES256", kid: "TESTKEY123" });
    expect(claims.iss).toBe("KMW97A6XG2");
  });

  it("uses Apple's sandbox for builds from Xcode", async () => {
    const [a, b] = await friends();
    await b.listen({}, "apns-sandbox");
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    expect(sent[0].url).toContain("https://api.sandbox.push.apple.com/");
  });

  it("tells an Android phone through Google", async () => {
    const [a, b] = await friends();
    const token = "fcm:" + "x".repeat(140);
    await b.listen({}, "fcm", token);
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const [{ url, headers, body }] = sent;
    expect(url).toBe("https://fcm.googleapis.com/v1/projects/staylow-test/messages:send");
    expect(headers.get("Authorization")).toBe("Bearer access");
    expect(body.message).toMatchObject({
      token,
      notification: { title: "Ana invites you to play" },
      data: { kind: "invite", player: a.id, name: "Ana" },
      android: { priority: "HIGH", notification: { channel_id: "invites", tag: `invite-${a.id}` } },
    });
    const ttl = Number(body.message.android.ttl.slice(0, -1));
    expect(ttl).toBeGreaterThan(290);
    expect(ttl).toBeLessThanOrEqual(300);
  });

  it("tells of a friend request and of the answer, once each", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    await a.listen();
    await b.listen();
    await a.call("POST", `/v1/friends/${b.id}`);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    expect(sent[0].body).toMatchObject({ kind: "request", from: a.id, aps: { alert: { title: "Ana wants to be friends" } } });
    expect(sent[0].headers.get("apns-priority")).toBe("5");
    await a.call("POST", `/v1/friends/${b.id}`);
    // Taken back and asked again: not a second time that day.
    await a.call("DELETE", `/v1/friends/${b.id}`);
    await a.call("POST", `/v1/friends/${b.id}`);
    await settle();
    expect(sent).toHaveLength(1);
    await b.call("POST", `/v1/friends/${a.id}`);
    await vi.waitFor(() => expect(sent).toHaveLength(2));
    expect(sent[1].body).toMatchObject({ kind: "accepted", from: b.id, aps: { alert: { title: "You and Bo are friends now" } } });
    await b.call("POST", `/v1/friends/${a.id}`);
    await settle();
    expect(sent).toHaveLength(2);
  });

  it("sends only what the player wants", async () => {
    const [a, b] = await friends();
    await b.listen({ invites: false });
    await invite(a, b);
    await settle();
    expect(sent).toHaveLength(0);
    const c = await phone("Cy");
    await b.listen({ friends: false });
    await c.call("POST", `/v1/friends/${b.id}`);
    await settle();
    expect(sent).toHaveLength(0);
    // Not even a turn was used up.
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
  });

  it("keeps players from recent games apart from friends", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    await recordPlayed(relayEnv, await a.pid(), [await b.pid()]);
    await b.listen({ strangers: false });
    expect((await invite(a, b)).status).toBe(200);
    await settle();
    expect(sent).toHaveLength(0);
    await b.listen({ invites: false, strangers: true });
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
  });

  it("notifies at most once a minute for the same player's invites", async () => {
    const [a, b] = await friends();
    await b.listen();
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    await invite(a, b, "XYZ789");
    await settle();
    expect(sent).toHaveLength(1);
    await later(61_000);
    await invite(a, b, "XYZ789");
    await vi.waitFor(() => expect(sent).toHaveLength(2));
  });

  it("stops for someone who causes too many in an hour", async () => {
    const [a, b] = await friends();
    await b.listen();
    const one = relayEnv.DB.prepare("INSERT INTO pushes (profile, sender, kind, sent) VALUES (?, ?, 'request', ?)");
    await relayEnv.DB.batch(Array.from({ length: MAX_AN_HOUR }, (_, i) => one.bind(`P${i}`, a.id, Date.now())));
    await invite(a, b);
    await settle();
    expect(sent).toHaveLength(0);
    await later(3_601_000);
    await invite(a, b);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
  });

  it("says nothing for refused invites, blocked players or suspended ones", async () => {
    const [a, b] = await friends();
    await b.listen();
    await b.call("POST", `/v1/blocks/${a.id}`);
    expect((await invite(a, b)).status).toBe(403);
    expect((await a.call("POST", `/v1/friends/${b.id}`)).status).toBe(404);
    const [c, d] = await friends();
    await d.listen();
    await relayEnv.DB.prepare("INSERT INTO bans (pid, since) VALUES (?, 0)").bind(await d.pid()).run();
    await invite(c, d);
    await settle();
    expect(sent).toHaveLength(0);
  });

  it("forgets phones that are gone, and only those", async () => {
    const gone: [number, unknown, string][] = [
      [410, { reason: "Unregistered" }, "apns"],
      [400, { reason: "BadDeviceToken" }, "apns"],
      [404, { error: { details: [{ errorCode: "UNREGISTERED" }] } }, "fcm"],
    ];
    const kept: [number, unknown, string][] = [
      [503, { reason: "ServiceUnavailable" }, "apns"],
      [429, { reason: "TooManyRequests" }, "apns"],
      [403, { reason: "ExpiredProviderToken" }, "apns"],
      [400, { error: { status: "INVALID_ARGUMENT" } }, "fcm"],
      [404, { error: { status: "NOT_FOUND" } }, "fcm"],
    ];
    vi.spyOn(console, "error").mockImplementation(() => {});
    for (const [list, left] of [[gone, 0], [kept, 1]] as const) {
      for (const [status, body, platform] of list) {
        const [a, b] = await friends();
        await b.listen({}, platform, platform === "fcm" ? "f".repeat(100) + b.id : appleToken());
        answer = () => Response.json(body, { status });
        sent = [];
        // The one who invites never notices.
        expect((await invite(a, b)).status).toBe(200);
        await vi.waitFor(() => expect(sent).toHaveLength(1));
        await settle();
        expect(await tokens(b), JSON.stringify(body)).toBe(left);
      }
    }
  });

  it("one phone failing doesn't keep the player's others from hearing", async () => {
    const [a, b] = await friends();
    await b.listen();
    const tablet = "dev-" + crypto.randomUUID();
    await relayEnv.DB.prepare("INSERT INTO devices (pid, profile) VALUES (?, ?)").bind(tablet, b.id).run();
    await relayEnv.DB.prepare("INSERT INTO push_tokens VALUES (?, 'fcm', ?, 1, 1, 1, ?)").bind(tablet, "t".repeat(90) + b.id, Date.now()).run();
    vi.spyOn(console, "error").mockImplementation(() => {});
    answer = (url) => new Response("{}", { status: url.includes("apple") ? 500 : 200 });
    await invite(a, b);
    await vi.waitFor(() => expect(sent.map((s) => s.url.includes("apple")).sort()).toEqual([false, true]));
  });

  it("keeps one token per phone, and a token for one phone only", async () => {
    const [a, b] = [await phone("Ana"), await phone("Bo")];
    const token = appleToken();
    await a.listen({}, "apns", token);
    await a.listen({}, "apns", appleToken());
    expect(await tokens(a)).toBe(1);
    await a.listen({}, "apns", token);
    // A reinstall: the same phone as a new player.
    await b.listen({}, "apns", token);
    expect([await tokens(a), await tokens(b)]).toEqual([0, 1]);
    await b.call("DELETE", "/v1/push");
    expect(await tokens(b)).toBe(0);
  });

  it("refuses what isn't a token, and phones without a profile", async () => {
    const a = await phone("Ana");
    for (const [platform, token] of [["apns", "nope"], ["apns", "../" + appleToken()], ["fcm", "has a space".repeat(5)], ["windows", appleToken()], ["constructor", appleToken()]]) {
      expect((await a.listen({}, platform, token)).status, `${platform} ${token}`).toBe(400);
    }
    expect((await a.call("PUT", "/v1/push", { platform: "apns", token: appleToken(), invites: true, friends: 1, strangers: false })).status).toBe(400);
    const nobody = new Phone();
    nobody.token = (await nobody.call("POST", "/v1/player/dev", { deviceId: crypto.randomUUID() })).body.token;
    expect((await nobody.listen()).status).toBe(404);
    nobody.token = "nope";
    expect((await nobody.listen()).status).toBe(401);
  });

  it("goes with the profile, and once a phone hasn't been heard from for long", async () => {
    const [a, b] = await friends();
    await b.listen();
    const pid = await b.pid();
    await b.call("DELETE", "/v1/profile");
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM push_tokens WHERE pid = ?").bind(pid).first("n")).toBe(0);
    await a.listen();
    await forgetOld(relayEnv);
    expect(await tokens(a)).toBe(1);
    await forgetOld(relayEnv, Date.now() + (TOKEN_DAYS + 1) * 86_400_000);
    expect(await tokens(a)).toBe(0);
  });

  it("is off without keys", async () => {
    const [a, b] = await friends();
    await b.listen();
    const off = { ...relayEnv, DB: relayEnv.DB, APP_ID: relayEnv.APP_ID, APNS_KEY: undefined, FCM_SERVICE_ACCOUNT: undefined } as Env;
    await sendPush(off, b.id, a.id, "invite", Date.now() + 60_000);
    expect(sent).toHaveLength(0);
  });
});
