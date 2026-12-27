import { env, exports } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import type { Env } from "../src/env";
import { FILL_WAIT_MS, GIVE_UP_MS, roomCode } from "../src/matchmaker";
import { ROOM_CODE } from "../src/index";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const base = "https://relay.test";
const relayEnv = env as unknown as Env;

async function devToken(): Promise<string> {
  const response = await worker().fetch(`${base}/v1/player/dev`, {
    method: "POST",
    body: JSON.stringify({ deviceId: crypto.randomUUID() }),
  });
  return ((await response.json()) as { token: string }).token;
}

class Waiter {
  readonly events: Record<string, any>[] = [];
  closed?: number;
  constructor(readonly ws: WebSocket) {
    ws.accept();
    ws.addEventListener("message", (event) => {
      this.events.push(JSON.parse(String(event.data).slice(1)));
    });
    ws.addEventListener("close", (event) => {
      this.closed = event.code;
    });
  }
  async next(type: string): Promise<Record<string, any>> {
    const deadline = Date.now() + 1000;
    for (;;) {
      const found = this.events.find((e) => e.t === type);
      if (found) return found;
      if (Date.now() > deadline) throw new Error(`no ${type}; have ${JSON.stringify(this.events)}`);
      await new Promise((r) => setTimeout(r, 20));
    }
  }
}

let version = 500;
async function queue(mode: string, v: number, token?: string): Promise<Waiter> {
  const response = await worker().fetch(`${base}/v1/match?mode=${mode}&v=${v}`, {
    headers: { Upgrade: "websocket", Authorization: `Bearer ${token ?? (await devToken())}` },
  });
  expect(response.status).toBe(101);
  const waiter = new Waiter(response.webSocket!);
  await new Promise((r) => setTimeout(r, 30));
  return waiter;
}

const stub = (mode: string, v: number) => relayEnv.MATCHMAKER.get(relayEnv.MATCHMAKER.idFromName(`${mode}:v${v}`));

describe("quick match", () => {
  it("pairs a Tag Team 2 at once: the first in is captain", async () => {
    const v = version++;
    const a = await queue("tagDuo", v);
    expect((await a.next("waiting")).count).toBe(1);
    const b = await queue("tagDuo", v);
    const [ma, mb] = [await a.next("matched"), await b.next("matched")];
    expect(ma.code).toBe(mb.code);
    expect(ROOM_CODE.test(ma.code)).toBe(true);
    expect([ma.role, mb.role]).toEqual(["host", "guest"]);
    expect(ma.size).toBe(2);
  });

  it("fills Survive up to 4, or starts with 2 after the fill wait", async () => {
    const v = version++;
    const four = [await queue("survive", v), await queue("survive", v), await queue("survive", v), await queue("survive", v)];
    const matched = await Promise.all(four.map((w) => w.next("matched")));
    expect(new Set(matched.map((m) => m.code)).size).toBe(1);
    expect(matched.map((m) => m.role)).toEqual(["host", "guest", "guest", "guest"]);

    const v2 = version++;
    const a = await queue("survive", v2);
    const b = await queue("survive", v2);
    expect((await b.next("waiting")).count).toBe(2);
    expect(a.events.some((e) => e.t === "matched")).toBe(false);
    await stub("survive", v2).group(Date.now() + FILL_WAIT_MS + 10);
    expect((await a.next("matched")).size).toBe(2);
    expect((await b.next("matched")).role).toBe("guest");
  });

  it("keeps modes and app versions apart", async () => {
    const v = version++;
    const a = await queue("tagDuo", v);
    const b = await queue("tagTeam", v);
    const c = await queue("tagDuo", v + 1000);
    await new Promise((r) => setTimeout(r, 100));
    for (const w of [a, b, c]) expect(w.events.some((e) => e.t === "matched")).toBe(false);
  });

  it("gives up after a while, and forgets players who leave", async () => {
    const v = version++;
    const a = await queue("tagTeam", v);
    const b = await queue("tagTeam", v);
    expect((await b.next("waiting")).count).toBe(2);
    b.ws.close(1000, "cancel");
    await new Promise((r) => setTimeout(r, 50));
    a.events.length = 0;
    await stub("tagTeam", v).group(Date.now());
    expect((await a.next("waiting")).count).toBe(1);
    await stub("tagTeam", v).group(Date.now() + GIVE_UP_MS + 10);
    await a.next("timeout");
  });

  it("refuses unknown modes, bad versions and no token", async () => {
    const token = await devToken();
    const ask = (q: string, auth = true) =>
      worker().fetch(`${base}/v1/match?${q}`, { headers: { Upgrade: "websocket", ...(auth ? { Authorization: `Bearer ${token}` } : {}) } });
    expect((await ask("mode=chess&v=11")).status).toBe(400);
    expect((await ask("mode=survive&v=x")).status).toBe(400);
    expect((await ask("mode=survive&v=11", false)).status).toBe(401);
  });

  it("makes valid room codes", () => {
    for (let i = 0; i < 200; i++) expect(ROOM_CODE.test(roomCode())).toBe(true);
  });
});
