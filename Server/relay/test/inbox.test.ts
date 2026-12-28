import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import type { Env } from "../src/env";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

let made = 0;
class Phone {
  id = "";
  token = "";
  heard: any[] = [];
  closed: number | null = null;
  ws!: WebSocket;
  call(method: string, path: string, body?: unknown) {
    return worker().fetch(`https://relay.test${path}`, { method, headers: { Authorization: `Bearer ${this.token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
  }
  open(headers: Record<string, string> = { Upgrade: "websocket" }) {
    return worker().fetch("https://relay.test/v1/inbox", { headers: { ...headers, Authorization: `Bearer ${this.token}` } });
  }
  async listen() {
    const response = await this.open();
    expect(response.status).toBe(101);
    this.ws = response.webSocket!;
    this.ws.accept();
    this.ws.addEventListener("message", (event) => void this.heard.push(JSON.parse(event.data as string)));
    this.ws.addEventListener("close", (event) => void (this.closed = event.code));
    return this;
  }
  /** The next thing said on the line. */
  async next() {
    for (let i = 0; i < 100 && this.heard.length === 0; i++) await new Promise((r) => setTimeout(r, 10));
    expect(this.heard.length).toBeGreaterThan(0);
    return this.heard.shift();
  }
}

/** `secret`: the same one is the same profile. */
async function phone(name: string, secret?: string): Promise<Phone> {
  const n = ++made;
  const it = new Phone();
  const signedIn = await worker().fetch("https://relay.test/v1/player/dev", { method: "POST", body: JSON.stringify({ deviceId: `inbox-phone-${n}` }) });
  it.token = ((await signedIn.json()) as { token: string }).token;
  it.id = ((await (await it.call("POST", "/v1/profile", { secret: secret ?? `inbox${n}`.padEnd(43, "x"), name })).json()) as { id: string }).id;
  return it;
}

async function friends(): Promise<[Phone, Phone]> {
  const [a, b] = [await phone("Ann"), await phone("Bob")];
  await a.call("POST", `/v1/friends/${b.id}`);
  await b.call("POST", `/v1/friends/${a.id}`);
  return [a, b];
}

describe("the live line", () => {
  it("brings an invite, and its going", async () => {
    const [a, b] = await friends();
    await b.listen();
    await a.call("POST", `/v1/invites/${b.id}`, { code: "ABC234" });
    const said = await b.next();
    expect(said.invites).toMatchObject([{ id: a.id, name: "Ann", code: "ABC234", friend: true }]);
    // The same as asking.
    const { slow, ...asked } = (await (await b.call("GET", "/v1/invites")).json()) as any;
    expect(asked).toEqual(said);
    await a.call("DELETE", `/v1/invites/${b.id}/sent`);
    expect((await b.next()).invites).toEqual([]);
  });

  it("tells the sender how the asked player stands", async () => {
    const [a, b] = await friends();
    await a.listen();
    await b.call("GET", "/v1/invites");
    await a.call("POST", `/v1/invites/${b.id}`, { code: "ABC234" });
    expect((await a.next()).sent).toEqual([{ id: b.id, code: "ABC234", status: "invited" }]);
    await b.call("POST", "/v1/invites", { status: "playing" });
    expect((await a.next()).sent).toMatchObject([{ status: "playing" }]);
    // The same again is no news.
    await b.call("POST", "/v1/invites", { status: "playing" });
    await b.call("DELETE", `/v1/invites/${a.id}?declined=1`);
    expect((await a.next()).sent).toMatchObject([{ status: "declined" }]);
    expect(a.heard).toEqual([]);
  });

  it("brings friend requests, and their going", async () => {
    const [a, b] = [await phone("Ann"), await phone("Bob")];
    await b.listen();
    await a.call("POST", `/v1/friends/${b.id}`);
    expect((await b.next()).requests).toMatchObject([{ id: a.id, name: "Ann" }]);
    await a.call("DELETE", `/v1/friends/${b.id}`);
    expect((await b.next()).requests).toEqual([]);
  });

  it("says nothing to anyone else, nor about a refused invite", async () => {
    const [a, b] = await friends();
    const stranger = await phone("Cat");
    await b.listen();
    await stranger.listen();
    expect((await stranger.call("POST", `/v1/invites/${b.id}`, { code: "ABC234" })).status).toBe(403);
    await a.call("POST", `/v1/invites/${b.id}`, { code: "ABC235" });
    expect((await b.next()).invites).toHaveLength(1);
    expect(b.heard).toEqual([]);
    expect(stranger.heard).toEqual([]);
  });

  it("keeps the order when a lot happens at once", async () => {
    const [a, b] = await friends();
    await b.listen();
    for (const code of ["ABC234", "ABC235", "ABC236"]) await a.call("POST", `/v1/invites/${b.id}`, { code });
    await a.call("DELETE", `/v1/invites/${b.id}/sent`);
    const said = [await b.next(), await b.next(), await b.next(), await b.next()];
    expect(said.at(-1).invites).toEqual([]);
  });

  it("reaches every phone of the player; answered on one, it goes from the other", async () => {
    const a = await phone("Ann");
    const one = await phone("Bob", "shared".padEnd(43, "s"));
    const two = await phone("Bob", "shared".padEnd(43, "s"));
    expect(two.id).toBe(one.id);
    await a.call("POST", `/v1/friends/${one.id}`);
    await one.call("POST", `/v1/friends/${a.id}`);
    await one.listen();
    await two.listen();
    await a.call("POST", `/v1/invites/${one.id}`, { code: "ABC234" });
    expect((await one.next()).invites).toHaveLength(1);
    expect((await two.next()).invites).toHaveLength(1);
    await one.call("DELETE", `/v1/invites/${a.id}`);
    expect((await two.next()).invites).toEqual([]);
  });

  it("the same phone's new line replaces its old one", async () => {
    const [a, b] = await friends();
    await b.listen();
    const old = b.ws;
    let closed = 0;
    old.addEventListener("close", (event) => void (closed = event.code));
    await b.listen();
    await a.call("POST", `/v1/invites/${b.id}`, { code: "ABC234" });
    await b.next();
    expect(closed).toBe(4002);
    expect(b.heard).toEqual([]);
  });

  it("needs a token, a profile and a WebSocket", async () => {
    const a = await phone("Ann");
    expect((await a.open({})).status).toBe(426);
    a.token = "nonsense";
    expect((await a.open()).status).toBe(401);
    const b = new Phone();
    const signedIn = await worker().fetch("https://relay.test/v1/player/dev", { method: "POST", body: JSON.stringify({ deviceId: "inbox-no-profile" }) });
    b.token = ((await signedIn.json()) as { token: string }).token;
    expect((await b.open()).status).toBe(404);
  });

  const showsOnline = async (to: Phone) => ((await (await to.call("GET", "/v1/friends")).json()) as any).friends[0].online as boolean;
  /** The relay hears of a closed line a moment later. */
  async function turns(to: Phone, online: boolean) {
    for (let i = 0; i < 100 && (await showsOnline(to)) !== online; i++) await new Promise((r) => setTimeout(r, 10));
    expect(await showsOnline(to)).toBe(online);
  }

  it("shows the player online from opening the game to closing it", async () => {
    const [a, b] = await friends();
    expect(await showsOnline(a)).toBe(false);
    await b.listen();
    await turns(a, true);
    await b.call("GET", "/v1/invites");
    b.ws.close(1001);
    await turns(a, false);
    // Back again, also straight away.
    await b.listen();
    await turns(a, true);
  });

  it("stays online with the game open on another phone, or on a new line", async () => {
    const a = await phone("Ann");
    const one = await phone("Bob", "two-open".padEnd(43, "s"));
    const two = await phone("Bob", "two-open".padEnd(43, "s"));
    await a.call("POST", `/v1/friends/${one.id}`);
    await one.call("POST", `/v1/friends/${a.id}`);
    await one.listen();
    await two.listen();
    await two.listen();
    one.ws.close(1001);
    await new Promise((r) => setTimeout(r, 200));
    expect(await showsOnline(a)).toBe(true);
    two.ws.close(1001);
    await turns(a, false);
  });
});
