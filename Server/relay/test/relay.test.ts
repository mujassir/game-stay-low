import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import type { Env } from "../src/env";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const base = "https://relay.test";
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

/** Rooms only take players with a profile. */
async function makeProfile(token: string): Promise<string> {
  const secret = (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);
  const response = await (exports as unknown as { default: Fetcher }).default.fetch(`${base}/v1/profile`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}` },
    body: JSON.stringify({ secret, name: "Player" }),
  });
  return ((await response.json()) as { id: string }).id;
}

async function devToken(device = crypto.randomUUID()): Promise<string> {
  const response = await worker().fetch(`${base}/v1/player/dev`, {
    method: "POST",
    body: JSON.stringify({ deviceId: device }),
  });
  expect(response.status).toBe(200);
  const { token } = (await response.json()) as { token: string };
  await makeProfile(token);
  return token;
}

/** A room socket that keeps what it hears. */
class Client {
  readonly frames: string[] = [];
  closed?: { code: number; reason: string };
  private waiters: (() => void)[] = [];

  constructor(readonly ws: WebSocket) {
    ws.accept();
    ws.addEventListener("message", (event) => {
      this.frames.push(String(event.data));
      this.wake();
    });
    ws.addEventListener("close", (event) => {
      this.closed = { code: event.code, reason: event.reason };
      this.wake();
    });
  }

  private wake() {
    for (const waiter of this.waiters.splice(0)) waiter();
  }

  /** The next frame matching, waiting up to a second. */
  async next(match: (frame: string) => boolean = () => true): Promise<string> {
    const deadline = Date.now() + 1000;
    for (;;) {
      const index = this.frames.findIndex(match);
      if (index >= 0) return this.frames.splice(index, 1)[0];
      if (Date.now() > deadline) throw new Error(`no matching frame; have ${JSON.stringify(this.frames)}`);
      await new Promise<void>((resolve) => {
        this.waiters.push(resolve);
        setTimeout(resolve, 50);
      });
    }
  }

  async event(type: string): Promise<Record<string, string>> {
    return JSON.parse((await this.next((f) => f.startsWith(`!{"t":"${type}"`))).slice(1));
  }

  async closedWith(): Promise<number> {
    const deadline = Date.now() + 1000;
    while (!this.closed && Date.now() < deadline) await new Promise((r) => setTimeout(r, 20));
    return this.closed?.code ?? -1;
  }
}

async function open(code: string, role: "host" | "guest", token?: string): Promise<Client> {
  const response = await worker().fetch(`${base}/v1/rooms/${code}?role=${role}`, {
    headers: { Upgrade: "websocket", Authorization: `Bearer ${token ?? (await devToken())}` },
  });
  expect(response.status).toBe(101);
  return new Client(response.webSocket!);
}

let roomCounter = 0;
/** A fresh valid code for each test: AAA222, AAA223… */
function newCode(): string {
  const n = roomCounter++;
  const digits = "23456789";
  return "ABC" + digits[Math.floor(n / 64) % 8] + digits[Math.floor(n / 8) % 8] + digits[n % 8];
}

describe("identity", () => {
  it("gives out challenges", async () => {
    const response = await worker().fetch(`${base}/v1/challenge`);
    const { challenge } = (await response.json()) as { challenge: string };
    expect(challenge).toMatch(/^c1\.\d+\./);
  });

  it("rejects an attestation with an expired or forged challenge before checking it", async () => {
    const response = await worker().fetch(`${base}/v1/player`, {
      method: "POST",
      body: JSON.stringify({ challenge: "c1.1.x.y", keyId: btoa("x".repeat(32)), attestation: "AAAA" }),
    });
    expect(response.status).toBe(401);
  });

  it("rejects bad bodies", async () => {
    const response = await worker().fetch(`${base}/v1/player`, { method: "POST", body: "nope" });
    expect(response.status).toBe(400);
  });

  it("refreshes only keys it knows", async () => {
    const { challenge } = (await (await worker().fetch(`${base}/v1/challenge`)).json()) as { challenge: string };
    const response = await worker().fetch(`${base}/v1/token`, {
      method: "POST",
      body: JSON.stringify({ challenge, keyId: btoa("k".repeat(32)), assertion: "AAAA" }),
    });
    expect(response.status).toBe(404);
  });
});

describe("rooms", () => {
  it("need a token and a valid code", async () => {
    const noToken = await worker().fetch(`${base}/v1/rooms/ABC234?role=host`, { headers: { Upgrade: "websocket" } });
    expect(noToken.status).toBe(401);
    const badCode = await worker().fetch(`${base}/v1/rooms/ABC123?role=host`, {
      headers: { Upgrade: "websocket", Authorization: `Bearer ${await devToken()}` },
    });
    expect(badCode.status).toBe(400);
    const noUpgrade = await worker().fetch(`${base}/v1/rooms/ABC234?role=host`);
    expect(noUpgrade.status).toBe(426);
  });

  it("tell a guest when no captain is waiting", async () => {
    const guest = await open(newCode(), "guest");
    expect(await guest.event("error")).toEqual({ t: "error", error: "notFound" });
    expect(await guest.closedWith()).toBe(4004);
  });

  it("pass lines between the captain and guests", async () => {
    const code = newCode();
    const host = await open(code, "host");
    expect(await host.event("hosting")).toEqual({ t: "hosting", code });

    const guest = await open(code, "guest");
    const { peer } = await guest.event("welcome");
    expect(await host.event("join")).toEqual({ t: "join", peer });

    // Guest → host, tagged with who sent it.
    guest.ws.send('{"hello":{"id":"g1"}}');
    expect(await host.next((f) => !f.startsWith("!"))).toBe(`${peer} {"hello":{"id":"g1"}}`);

    // Host → that guest, and → everyone.
    const other = await open(code, "guest");
    const { peer: otherPeer } = await other.event("welcome");
    await host.event("join");
    host.ws.send(`${peer} {"lobby":1}`);
    expect(await guest.next()).toBe('{"lobby":1}');
    host.ws.send('* {"start":1}');
    expect(await guest.next()).toBe('{"start":1}');
    expect(await other.next()).toBe('{"start":1}');
    expect(other.frames).toEqual([]);

    // A guest leaving tells the captain.
    other.ws.close(1000, "bye");
    expect(await host.event("left")).toEqual({ t: "left", peer: otherPeer });
  });

  it("hold the captain and three guests", async () => {
    const code = newCode();
    const host = await open(code, "host");
    await host.event("hosting");
    for (let i = 0; i < 3; i++) await (await open(code, "guest")).event("welcome");
    const fifth = await open(code, "guest");
    expect(await fifth.event("error")).toEqual({ t: "error", error: "full" });
    expect(await fifth.closedWith()).toBe(4029);
  });

  it("close for everyone when the captain leaves", async () => {
    const code = newCode();
    const host = await open(code, "host");
    await host.event("hosting");
    const guest = await open(code, "guest");
    await guest.event("welcome");
    host.ws.close(1000, "bye");
    expect(await guest.event("hostLeft")).toEqual({ t: "hostLeft" });
    expect(await guest.closedWith()).toBe(4001);
    // And the code is free again.
    const late = await open(code, "guest");
    expect(await late.event("error")).toEqual({ t: "error", error: "notFound" });
  });

  it("keep a code for its captain", async () => {
    const code = newCode();
    const captainToken = await devToken("captain-phone");
    const host = await open(code, "host", captainToken);
    await host.event("hosting");

    const intruder = await open(code, "host");
    expect(await intruder.event("error")).toEqual({ t: "error", error: "taken" });
    expect(await intruder.closedWith()).toBe(4009);

    // The same player again (reopened their link): a fresh room, the old socket replaced.
    const guest = await open(code, "guest");
    await guest.event("welcome");
    const again = await open(code, "host", captainToken);
    await again.event("hosting");
    expect(await host.closedWith()).toBe(4002);
    expect(await guest.event("hostLeft")).toEqual({ t: "hostLeft" });
    const next = await open(code, "guest");
    const { peer } = await next.event("welcome");
    expect(await again.event("join")).toEqual({ t: "join", peer });
  });

  it("drop oversized frames", async () => {
    const code = newCode();
    const host = await open(code, "host");
    await host.event("hosting");
    host.ws.send("* " + "x".repeat(9000));
    expect(await host.closedWith()).toBe(4013);
  });
});

describe("safety in rooms", () => {
  /** A player with a profile, and calls as them. */
  async function player() {
    const token = await devToken();
    const id = await makeProfile(token);
    const call = (method: string, path: string, body?: unknown) =>
      worker().fetch(base + path, { method, headers: { Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
    return { token, id, call };
  }
  const openAs = async (code: string, role: "host" | "guest", token: string, member: string) => {
    const response = await worker().fetch(`${base}/v1/rooms/${code}?role=${role}&member=${member}`, {
      headers: { Upgrade: "websocket", Authorization: `Bearer ${token}` },
    });
    return new Client(response.webSocket!);
  };

  it("tells everyone whose player ID is whose, so they can report", async () => {
    const code = newCode();
    const [a, b] = [await player(), await player()];
    const host = await openAs(code, "host", a.token, "AAAA");
    await host.event("hosting");
    const guest = await openAs(code, "guest", b.token, "BBBB");
    const players = [{ member: "AAAA", id: a.id }, { member: "BBBB", id: b.id }];
    expect(await host.event("players")).toEqual({ t: "players", players });
    expect(await guest.event("players")).toEqual({ t: "players", players });
    await expect.poll(async () => (await b.call("POST", `/v1/reports/${a.id}`, { reason: "voice" })).status).toBe(200);
  });

  it("keeps blocked players apart, whoever blocked, captain or guest", async () => {
    const [a, b, c] = [await player(), await player(), await player()];
    await a.call("POST", `/v1/blocks/${b.id}`);
    for (const [captain, joining] of [[a, b], [b, a]]) {
      const code = newCode();
      await (await openAs(code, "host", captain.token, "HHHH")).event("hosting");
      const guest = await openAs(code, "guest", joining.token, "GGGG");
      expect(await guest.event("error")).toEqual({ t: "error", error: "unavailable" });
      expect(await guest.closedWith()).toBe(4003);
    }
    const code = newCode();
    await (await openAs(code, "host", c.token, "CCCC")).event("hosting");
    await (await openAs(code, "guest", a.token, "AAAA")).event("welcome");
    expect((await (await openAs(code, "guest", b.token, "BBBB")).event("error")).error).toBe("unavailable");
    await a.call("DELETE", `/v1/blocks/${b.id}`);
    await (await openAs(code, "guest", b.token, "BBBB")).event("welcome");
  });

  it("lets only the captain remove a guest", async () => {
    const code = newCode();
    const host = await open(code, "host");
    await host.event("hosting");
    const [one, two] = [await open(code, "guest"), await open(code, "guest")];
    const peerOne = (await one.event("welcome")).peer;
    const peerTwo = (await two.event("welcome")).peer;
    two.ws.send(`!{"t":"kick","peer":"${peerOne}"}`);
    host.ws.send(`!{"t":"kick","peer":"${peerTwo}"}`);
    expect(await two.closedWith()).toBe(4001);
    host.ws.send('* {"still":1}');
    expect(await one.next((f) => !f.startsWith("!"))).toBe('{"still":1}');
    expect(one.closed).toBeUndefined();
  });

  it("turns away suspended players and those without a profile", async () => {
    const p = await player();
    await relayEnv.DB.prepare("INSERT INTO bans (pid, since) SELECT pid, 0 FROM devices WHERE profile = ?").bind(p.id).run();
    expect((await (await open(newCode(), "host", p.token)).event("error")).error).toBe("suspended");
    const q = await player();
    await q.call("DELETE", "/v1/profile");
    expect((await (await open(newCode(), "host", q.token)).event("error")).error).toBe("noProfile");
  });
});

describe("player keys", () => {
  it("register once, then move the counter on with each assertion", async () => {
    const { env } = await import("cloudflare:workers");
    const { makeChain, fakeAttestation, fakeAssertion } = await import("./fakeAttest");
    const { verifyAttestation } = await import("../src/appAttest");
    const appId = "KMW97A6XG2.com.mujassir.staylow";
    const chain = await makeChain();
    const fake = await fakeAttestation(chain, { appId, challenge: "c" });
    const { spki } = await verifyAttestation({ attestation: fake.attestation, keyId: fake.keyId, challenge: "c", appId, environments: ["production"], rootDer: chain.rootDer });
    const keys = (env as unknown as import("../src/env").Env).PLAYER_KEYS;
    const stub = keys.get(keys.idFromName("key-" + crypto.randomUUID()));

    const first = await stub.register(spki, "production");
    expect(first.ok).toBe(true);
    expect((await stub.register(spki, "production")).ok).toBe(false);

    const one = await fakeAssertion(fake.key.privateKey, { appId, clientData: "a", counter: 1 });
    const result = await stub.assert(one, "a");
    expect(result).toEqual({ ok: true, pid: (first as { pid: string }).pid });
    expect(await stub.assert(one, "a")).toEqual({ ok: false, reason: "replayed assertion" });
    const two = await fakeAssertion(fake.key.privateKey, { appId, clientData: "b", counter: 2 });
    expect((await stub.assert(two, "b")).ok).toBe(true);
  });
});
