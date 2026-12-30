import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { certificateSpki, maskEmail } from "../src/accounts";
import { concat, toBase64Url, utf8 } from "../src/bytes";
import type { Env } from "../src/env";
import { cleanEmail, MAX_CODE_TRIES } from "../src/links";
import { freePlayerId, MAX_FRIENDS } from "../src/profiles";
import { forgetOld } from "../src/safety";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
const base = "https://relay.test";
const BUNDLE = "com.mujassir.staylow";
const GOOGLE_APP = "android.test.apps.googleusercontent.com";

// MARK: Stand-ins for Apple and Google

const RSA = { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: Uint8Array.of(1, 0, 1), hash: "SHA-256" } as const;
const b64 = (bytes: ArrayBuffer | Uint8Array) => toBase64Url(new Uint8Array(bytes as ArrayBuffer));

interface Signer {
  kid: string;
  pair: CryptoKeyPair;
  jwk: JsonWebKey & { kid: string };
}

async function signer(): Promise<Signer> {
  const pair = (await crypto.subtle.generateKey(RSA, true, ["sign", "verify"])) as CryptoKeyPair;
  const kid = crypto.randomUUID();
  return { kid, pair, jwk: { ...((await crypto.subtle.exportKey("jwk", pair.publicKey)) as JsonWebKey), kid } };
}

async function token(by: Signer, claims: Record<string, unknown>): Promise<string> {
  const part = (value: unknown) => toBase64Url(utf8(JSON.stringify(value)));
  const text = `${part({ alg: "RS256", kid: by.kid })}.${part({ exp: Math.floor(Date.now() / 1000) + 600, ...claims })}`;
  return `${text}.${b64(await crypto.subtle.sign(RSA.name, by.pair.privateKey, utf8(text)))}`;
}

// Just enough DER for a certificate that holds a key.
function tlv(tag: number, ...parts: Uint8Array[]): Uint8Array {
  const value = concat(...parts);
  const size = value.length < 0x80 ? [value.length] : value.length < 0x100 ? [0x81, value.length] : [0x82, value.length >> 8, value.length & 0xff];
  return concat(Uint8Array.of(tag, ...size), value);
}
const certificateWith = (spki: Uint8Array) => {
  const name = tlv(0x30);
  const tbs = tlv(0x30, tlv(0xa0, tlv(0x02, Uint8Array.of(2))), tlv(0x02, Uint8Array.of(1)), tlv(0x30), name, tlv(0x30), name, spki);
  return tlv(0x30, tbs, tlv(0x30), tlv(0x03, Uint8Array.of(0)));
};

let appleKeys: Signer;
let googleKeys: Signer;
let gameCenter: Signer;
let gameCenterCert: Uint8Array;
/** Calls to Apple's token and revoke addresses. */
let appleCalls: { url: string; fields: URLSearchParams }[] = [];
let mail: { to: string; from: string; subject: string; text: string; html?: string }[] = [];
let mailWorks = true;

const outside = async (input: RequestInfo | URL, init?: RequestInit) => {
  const url = String(input);
  if (url === "https://appleid.apple.com/auth/keys") return Response.json({ keys: [appleKeys.jwk] });
  if (url === "https://www.googleapis.com/oauth2/v3/certs") return Response.json({ keys: [googleKeys.jwk] });
  if (url.startsWith("https://static.gc.apple.com/")) return new Response(gameCenterCert);
  if (url.startsWith("https://appleid.apple.com/auth/")) {
    appleCalls.push({ url, fields: new URLSearchParams(String(init?.body)) });
    return Response.json({ refresh_token: "refresh-for-" + new URLSearchParams(String(init?.body)).get("code") });
  }
  if (url === "https://oauth2.googleapis.com/token") {
    const fields = new URLSearchParams(String(init?.body));
    if (fields.get("client_secret") !== "games-secret" || !fields.get("code")?.startsWith("code-")) return new Response("{}", { status: 400 });
    return Response.json({ access_token: fields.get("code")!.replace("code-", "access-") });
  }
  if (url === "https://www.googleapis.com/games/v1/players/me") {
    return Response.json({ playerId: new Headers(init?.headers).get("Authorization")!.replace("Bearer access-", "g") });
  }
  return new Response("{}", { status: 404 });
};

beforeAll(async () => {
  await applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS);
  [appleKeys, googleKeys, gameCenter] = await Promise.all([signer(), signer(), signer()]);
  gameCenterCert = certificateWith(new Uint8Array((await crypto.subtle.exportKey("spki", gameCenter.pair.publicKey)) as ArrayBuffer));
  relayEnv.EMAIL = {
    send: async (message) => {
      if (!mailWorks) throw Object.assign(new Error("suppressed"), { code: "E_RECIPIENT_SUPPRESSED" });
      mail.push(message);
    },
  };
});

beforeEach(() => {
  appleCalls = [];
  mail = [];
  mailWorks = true;
  vi.spyOn(globalThis, "fetch").mockImplementation(outside);
});
afterEach(() => vi.restoreAllMocks());

// MARK: Phones

let n = 0;
const unique = (prefix: string) => `${prefix}${++n}x${crypto.randomUUID().slice(0, 6)}`;

class Phone {
  id = "";
  token = "";
  pid = "";
  secret = (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);
  async call(method: string, path: string, body?: unknown): Promise<{ status: number; body: any }> {
    const response = await worker().fetch(base + path, {
      method,
      headers: { Authorization: `Bearer ${this.token}` },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() };
  }
  async save(fields: Record<string, unknown> = {}) {
    const saved = await this.call("POST", "/v1/profile", { secret: this.secret, ...fields });
    this.id = saved.body.id;
    return saved;
  }
  link(provider: string, proof: unknown) {
    return this.call("POST", `/v1/links/${provider}`, proof);
  }
  resolve(ticket: string, action: string, keep?: string) {
    return this.call("POST", "/v1/links/resolve", { ticket, action, keep });
  }
  async linked(): Promise<string[]> {
    return (await this.call("GET", "/v1/links")).body.links.map((l: { provider: string }) => l.provider);
  }
  async friends(): Promise<any[]> {
    return (await this.call("GET", "/v1/friends")).body.friends;
  }
  async google(account: string, claims: Record<string, unknown> = {}) {
    const challenge = await newChallenge();
    return this.link("google", { challenge, idToken: await token(googleKeys, { iss: "https://accounts.google.com", aud: GOOGLE_APP, sub: account, nonce: challenge, ...claims }) });
  }
}

async function newChallenge(): Promise<string> {
  return ((await (await worker().fetch(`${base}/v1/challenge`)).json()) as { challenge: string }).challenge;
}

/** A phone, with a profile unless `name` is null. `secret`: the same one is the same profile. */
async function phone(name: string | null = unique("Link"), secret?: string): Promise<Phone> {
  const p = new Phone();
  const response = await worker().fetch(`${base}/v1/player/dev`, { method: "POST", body: JSON.stringify({ deviceId: crypto.randomUUID() }) });
  ({ token: p.token, playerId: p.pid } = (await response.json()) as { token: string; playerId: string });
  if (secret) p.secret = secret;
  if (name !== null) await p.save({ name, findable: true });
  return p;
}

async function befriend(a: Phone, b: Phone) {
  expect((await a.call("POST", `/v1/friends/${b.id}`)).body.state).toBe("sent");
  expect((await b.call("POST", `/v1/friends/${a.id}`)).body.state).toBe("friends");
}

const state = async (of: string, about: string) =>
  relayEnv.DB.prepare("SELECT state FROM friends WHERE profile = ? AND friend = ?").bind(of, about).first<string>("state");
const exists = async (id: string) => (await relayEnv.DB.prepare("SELECT 1 FROM profiles WHERE id = ?").bind(id).first()) !== null;

async function gameCenterProof(playerId: string, change: Record<string, unknown> = {}) {
  const timestamp = Date.now();
  const salt = crypto.getRandomValues(new Uint8Array(8));
  const time = new Uint8Array(8);
  new DataView(time.buffer).setBigUint64(0, BigInt(timestamp));
  const signature = await crypto.subtle.sign(RSA.name, gameCenter.pair.privateKey, concat(utf8(playerId), utf8(BUNDLE), time, salt));
  return { playerId, publicKeyUrl: "https://static.gc.apple.com/public-key/gc-prod-9.cer", signature: b64(signature), salt: b64(salt), timestamp, ...change };
}

// MARK: Tests

describe("linking an account", () => {
  it("says what can be linked, and links a Google account once", async () => {
    const a = await phone();
    const before = (await a.call("GET", "/v1/links")).body;
    expect(before.links).toEqual([]);
    expect(before.methods).toEqual(["gamecenter", "apple", "playgames", "google", "email"]);

    const account = unique("google");
    const first = await a.google(account);
    expect(first.status).toBe(200);
    expect(first.body).toMatchObject({ linked: true, links: [{ provider: "google" }] });
    expect((await a.google(account)).body.linked).toBe(true);
    // A second Google account on the same profile: not while the first is there.
    expect((await a.google(unique("google"))).status).toBe(409);
    expect(await a.linked()).toEqual(["google"]);
  });

  it("says which account each link is: a masked address or its name there", async () => {
    const a = await phone();
    await a.google(unique("google"), { email: "Someone.Else@Gmail.com" });
    const player = unique("T:_gc");
    await a.link("gamecenter", await gameCenterProof(player, { name: "  Low\nRoller  " }));
    const labels = async () => Object.fromEntries((await a.call("GET", "/v1/links")).body.links.map((l: { provider: string; label: string | null }) => [l.provider, l.label]));
    expect(await labels()).toEqual({ google: "so•••e@gmail.com", gamecenter: "Low Roller" });
    // Linked again under a new name there: the label follows.
    await a.link("gamecenter", await gameCenterProof(player, { name: "High Roller" }));
    expect((await labels()).gamecenter).toBe("High Roller");
    // No name given: none shown.
    const b = await phone();
    await b.google(unique("google"));
    expect((await b.call("GET", "/v1/links")).body.links).toMatchObject([{ provider: "google", label: null }]);
  });

  it("keeps only a keyed hash of the account", async () => {
    const a = await phone();
    const account = unique("google");
    await a.google(account);
    const row = await relayEnv.DB.prepare("SELECT account FROM links WHERE profile = ?").bind(a.id).first<string>("account");
    expect(row).toHaveLength(43);
    expect(row).not.toContain(account);
  });

  it("refuses Google tokens for another app, another sign-in, or signed by someone else", async () => {
    const a = await phone();
    const account = unique("google");
    expect((await a.google(account, { aud: "someone.else.apps.googleusercontent.com" })).status).toBe(401);
    expect((await a.google(account, { iss: "https://accounts.example.com" })).status).toBe(401);
    expect((await a.google(account, { nonce: await newChallenge() })).status).toBe(401);
    expect((await a.google(account, { exp: Math.floor(Date.now() / 1000) - 3600 })).status).toBe(401);
    const challenge = await newChallenge();
    const forged = await token({ ...(await signer()), kid: googleKeys.kid }, { iss: "https://accounts.google.com", aud: GOOGLE_APP, sub: account, nonce: challenge });
    expect((await a.link("google", { challenge, idToken: forged })).status).toBe(401);
    expect((await a.link("google", { challenge, idToken: "not.a.token" })).status).toBe(401);
    expect(await a.linked()).toEqual([]);
  });

  it("links Sign in with Apple, keeps its refresh token and tells Apple when the link goes", async () => {
    const a = await phone();
    const account = unique("apple");
    const proof = async (claims: Record<string, unknown> = {}) => {
      const challenge = await newChallenge();
      return { challenge, authorizationCode: "c1", identityToken: await token(appleKeys, { iss: "https://appleid.apple.com", aud: BUNDLE, sub: account, nonce: challenge, ...claims }) };
    };
    expect((await a.link("apple", await proof({ aud: "com.someone.else" }))).status).toBe(401);
    expect((await a.link("apple", await proof())).body.linked).toBe(true);
    expect(appleCalls).toHaveLength(1);
    expect(appleCalls[0].url).toBe("https://appleid.apple.com/auth/token");
    expect(appleCalls[0].fields.get("client_id")).toBe(BUNDLE);
    expect(appleCalls[0].fields.get("client_secret")!.split(".")).toHaveLength(3);

    expect((await a.call("DELETE", "/v1/links/apple")).body.links).toEqual([]);
    expect(appleCalls[1].url).toBe("https://appleid.apple.com/auth/revoke");
    expect(appleCalls[1].fields.get("token")).toBe("refresh-for-c1");
  });

  it("links Game Center with Apple's signature only", async () => {
    const a = await phone();
    const player = unique("T:_gc");
    expect(certificateSpki(gameCenterCert)[0]).toBe(0x30);
    expect((await a.link("gamecenter", await gameCenterProof(player, { publicKeyUrl: "https://static.gc.apple.com.evil.test/key.cer" }))).status).toBe(401);
    expect((await a.link("gamecenter", await gameCenterProof(player, { publicKeyUrl: "http://static.gc.apple.com/key.cer" }))).status).toBe(401);
    expect((await a.link("gamecenter", await gameCenterProof(player, { playerId: "T:_someone_else" }))).status).toBe(401);
    expect((await a.link("gamecenter", await gameCenterProof(player, { timestamp: Date.now() - 2 * 3600_000 }))).status).toBe(401);
    expect((await a.link("gamecenter", await gameCenterProof(player))).body.linked).toBe(true);
    expect(await a.linked()).toEqual(["gamecenter"]);
  });

  it("links Play Games with the server code", async () => {
    const a = await phone();
    expect((await a.link("playgames", { serverAuthCode: "wrong" })).status).toBe(401);
    expect((await a.link("playgames", { serverAuthCode: `code-${unique("pg")}` })).body.linked).toBe(true);
    expect(await a.linked()).toEqual(["playgames"]);
  });

  it("needs a profile and a kind of account it knows", async () => {
    const none = await phone(null);
    expect((await none.call("GET", "/v1/links")).status).toBe(404);
    const a = await phone();
    expect((await a.link("facebook", {})).status).toBe(404);
    expect((await a.call("PUT", "/v1/links/google", {})).status).toBe(404);
  });
});

describe("email codes", () => {
  const codeIn = (message: { text: string }) => /\b(\d{6})\b/.exec(message.text)![1];

  it("links an address with the code sent to it, and keeps only a masked form of it", async () => {
    const a = await phone();
    const name = unique("me");
    const address = `${name}@example.com`;
    expect((await a.call("POST", "/v1/links/email/code", { email: `  ${address.toUpperCase()} ` })).status).toBe(200);
    expect(mail).toHaveLength(1);
    expect(mail[0]).toMatchObject({ to: address, from: "Stay Low <codes@staylow.test>" });
    const code = codeIn(mail[0]);
    // Where mail apps look for a code to copy or fill in: whole, and next to "verification code".
    expect(mail[0].subject).toBe(`${code} is your Stay Low verification code`);
    expect(mail[0].text.startsWith(`Your Stay Low verification code is ${code}`)).toBe(true);
    expect(mail[0].html).toContain(`>${code}</span>`);
    expect(mail[0].html).toContain(`Your Stay Low verification code is ${code}`);
    const wrong = code === "000000" ? "000001" : "000000";
    expect((await a.link("email", { code: wrong })).status).toBe(401);
    const label = `${name.slice(0, 2)}•••${name.slice(-1)}@example.com`;
    expect((await a.link("email", { code })).body).toMatchObject({ linked: true, links: [{ provider: "email", label }] });
    // Once only.
    expect((await a.link("email", { code })).status).toBe(401);
    const kept = JSON.stringify((await relayEnv.DB.prepare("SELECT * FROM links WHERE profile = ?").bind(a.id).all()).results);
    expect(kept).not.toContain(address);
    expect(kept).not.toContain(name);
    expect(kept).not.toContain(code);
  });

  it("masks an address down to what tells it from another", () => {
    expect(maskEmail("mujassir@gmail.com")).toBe("mu•••r@gmail.com");
    expect(maskEmail("anna@example.com")).toBe("a•••a@example.com");
    expect(maskEmail("jo@example.com")).toBe("j•••@example.com");
    expect(maskEmail("x@example.com")).toBe("x•••@example.com");
  });

  it("stops after a few wrong codes, and after ten minutes", async () => {
    const a = await phone();
    await a.call("POST", "/v1/links/email/code", { email: `${unique("me")}@example.com` });
    const code = codeIn(mail[0]);
    const wrong = code === "111111" ? "111112" : "111111";
    for (let i = 0; i < MAX_CODE_TRIES; i++) expect((await a.link("email", { code: wrong })).body.error).toBe("That code isn't right.");
    expect((await a.link("email", { code })).body.error).toBe("That code has expired. Ask for a new one.");

    const b = await phone();
    await b.call("POST", "/v1/links/email/code", { email: `${unique("me")}@example.com` });
    await relayEnv.DB.prepare("UPDATE email_codes SET sent = sent - 11 * 60000 WHERE pid = ?").bind(b.pid).run();
    expect((await b.link("email", { code: codeIn(mail[1]) })).status).toBe(401);
  });

  it("doesn't send a stream of emails, or to what isn't an address", async () => {
    const a = await phone();
    const address = `${unique("me")}@example.com`;
    expect((await a.call("POST", "/v1/links/email/code", { email: "not an address" })).status).toBe(400);
    expect((await a.call("POST", "/v1/links/email/code", { email: address })).status).toBe(200);
    expect((await a.call("POST", "/v1/links/email/code", { email: address })).status).toBe(429);
    for (let i = 0; i < 2; i++) expect((await (await phone()).call("POST", "/v1/links/email/code", { email: address })).status).toBe(200);
    expect((await (await phone()).call("POST", "/v1/links/email/code", { email: address })).status).toBe(429);
    expect(mail).toHaveLength(3);
    expect(cleanEmail("a@b")).toBeNull();
    expect(cleanEmail("a b@c.de")).toBeNull();
    expect(cleanEmail(" A@B.de ")).toBe("a@b.de");
  });

  it("says so when the email can't be sent, and forgets old codes", async () => {
    const a = await phone();
    mailWorks = false;
    expect((await a.call("POST", "/v1/links/email/code", { email: `${unique("me")}@example.com` })).status).toBe(502);
    mailWorks = true;
    expect((await a.call("POST", "/v1/links/email/code", { email: `${unique("me")}@example.com` })).status).toBe(200);
    await forgetOld(relayEnv, Date.now() + 2 * 24 * 3600_000);
    expect(await relayEnv.DB.prepare("SELECT 1 FROM email_codes WHERE pid = ?").bind(a.pid).first()).toBeNull();
  });
});

describe("an account that's on another profile", () => {
  it("offers both profiles, and switches this phone to the found one", async () => {
    const old = await phone("Old Phone");
    const friend = await phone();
    await befriend(old, friend);
    const account = unique("google");
    await old.google(account);

    const fresh = await phone("New Phone");
    const freshId = fresh.id;
    const asked = await fresh.google(account);
    expect(asked.body).toMatchObject({
      linked: false,
      found: { id: old.id, name: "Old Phone", friends: 1 },
      mine: { id: freshId, name: "New Phone", friends: 0, goes: true },
    });
    // Nothing changed yet.
    expect((await fresh.save()).body.id).toBe(freshId);

    const done = await fresh.resolve(asked.body.ticket, "switch");
    expect(done.body).toMatchObject({ linked: true, profile: { id: old.id, name: "Old Phone" }, links: [{ provider: "google" }] });
    expect((await fresh.save()).body.id).toBe(old.id);
    expect((await fresh.friends()).map((f) => f.id)).toEqual([friend.id]);
    // The profile it left had nothing else leading to it.
    expect(await exists(freshId)).toBe(false);
    // The old phone still has it too.
    expect((await old.save()).body.id).toBe(old.id);
  });

  it("gets the found profile back with this phone's secret afterwards", async () => {
    const old = await phone();
    const account = unique("google");
    await old.google(account);
    const fresh = await phone();
    const left = fresh.id;
    // Another phone on the profile it leaves: that one stays.
    const other = await phone(null, fresh.secret);
    expect((await other.save()).body.id).toBe(left);
    const asked = await fresh.google(account);
    expect(asked.body.mine.goes).toBe(false);
    await fresh.resolve(asked.body.ticket, "switch");
    expect(await exists(left)).toBe(true);
    expect((await fresh.save()).body.id).toBe(old.id);

    const reinstalled = await phone(null, fresh.secret);
    expect((await reinstalled.save()).body.id).toBe(old.id);
    expect((await other.save()).body.id).toBe(left);
  });

  it("only takes a ticket from the phone it was made for, and in time", async () => {
    const old = await phone();
    const account = unique("google");
    await old.google(account);
    const fresh = await phone();
    const thief = await phone();
    const { ticket } = (await fresh.google(account)).body;
    expect((await thief.resolve(ticket, "switch")).status).toBe(401);
    expect((await fresh.resolve(ticket + "x", "switch")).status).toBe(401);
    expect((await fresh.resolve(ticket, "merge")).status).toBe(400);
    expect((await fresh.resolve(ticket, "delete")).status).toBe(400);
    vi.useFakeTimers({ now: Date.now() + 11 * 60_000, toFake: ["Date"] });
    try {
      expect((await fresh.resolve(ticket, "switch")).status).toBe(401);
    } finally {
      vi.useRealTimers();
    }
    expect((await fresh.save()).body.id).toBe(fresh.id);
  });

  it("joins two profiles into one, keeping this phone's", async () => {
    const mine = await phone("Mine");
    const found = await phone("Found");
    const [both, onlyMine, onlyFound, askedMine, blocked, wantsFound] = await Promise.all([1, 2, 3, 4, 5, 6].map(() => phone()));
    await befriend(mine, found);
    await befriend(mine, both);
    await befriend(found, both);
    await befriend(mine, onlyMine);
    await befriend(found, onlyFound);
    // Mine asked them, and they asked Found: both want it.
    await mine.call("POST", `/v1/friends/${askedMine.id}`);
    await askedMine.call("POST", `/v1/friends/${found.id}`);
    // A friend of Mine that Found blocked.
    await befriend(mine, blocked);
    await found.call("POST", `/v1/blocks/${blocked.id}`);
    await wantsFound.call("POST", `/v1/friends/${found.id}`);
    await found.call("PATCH", `/v1/friends/${both.id}`, { nickname: "Bo", pinned: true });
    await both.call("PATCH", `/v1/friends/${found.id}`, { nickname: "Their name for Found" });
    await both.call("PATCH", `/v1/friends/${mine.id}`, { nickname: "Their name for Mine" });

    const account = unique("google");
    await found.google(account);
    await found.link("playgames", { serverAuthCode: `code-${unique("pg")}` });
    await mine.link("playgames", { serverAuthCode: `code-${unique("pg")}` });
    const asked = await mine.google(account);
    expect(asked.body.mine.goes).toBe(false);
    const done = await mine.resolve(asked.body.ticket, "merge", "mine");
    expect(done.body).toMatchObject({ linked: true, profile: { id: mine.id, name: "Mine" }, leftOut: 0 });
    // One account of each kind: Mine's own Play Games stays, Found's Google comes over.
    expect(done.body.links.map((l: any) => l.provider).sort()).toEqual(["google", "playgames"]);

    const friends = await mine.friends();
    const of = (p: Phone) => friends.find((f) => f.id === p.id);
    expect(friends).toHaveLength(5);
    expect(of(both)).toMatchObject({ state: "friends", nickname: "Bo", pinned: true });
    expect(of(onlyMine)?.state).toBe("friends");
    expect(of(onlyFound)?.state).toBe("friends");
    expect(of(askedMine)?.state).toBe("friends");
    expect(of(wantsFound)?.state).toBe("received");
    expect(of(blocked)).toBeUndefined();
    // The others' side of it.
    expect(await state(onlyFound.id, mine.id)).toBe("friends");
    expect(await state(askedMine.id, mine.id)).toBe("friends");
    expect(await state(wantsFound.id, mine.id)).toBe("sent");
    expect(await state(blocked.id, mine.id)).toBeNull();
    expect((await both.friends()).map((f) => [f.id, f.nickname])).toEqual([[mine.id, "Their name for Mine"]]);
    expect((await mine.call("GET", "/v1/blocks")).body.players.map((p: any) => p.id)).toEqual([blocked.id]);
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM friends WHERE profile = ?1 OR friend = ?1").bind(found.id).first("n")).toBe(0);

    // Found's phone is on the one profile now, and its ID is never given out again.
    const foundId = found.id;
    expect((await found.save()).body.id).toBe(mine.id);
    expect(await exists(foundId)).toBe(false);
    const offers = [foundId, "KHE285"];
    expect(await freePlayerId(relayEnv, () => offers.shift()!)).toBe("KHE285");
    expect((await wantsFound.call("POST", "/v1/players/search", { query: foundId })).body.players).toEqual([]);
  });

  it("joins them keeping the found one, and leaves out friends past the limit", async () => {
    const mine = await phone("Mine");
    const found = await phone("Found");
    const friend = await phone();
    const late = await phone();
    await befriend(mine, friend);
    await befriend(mine, late);
    await relayEnv.DB.prepare("UPDATE friends SET since = since + 1000 WHERE profile = ? AND friend = ?").bind(mine.id, late.id).run();
    // Found's list has room for one more.
    const fill = relayEnv.DB.prepare("INSERT INTO friends (profile, friend, state, since) VALUES (?, ?, 'friends', 1)");
    await relayEnv.DB.batch(Array.from({ length: MAX_FRIENDS - 1 }, (_, i) => fill.bind(found.id, `FILL${i}`)));
    // Reports about the one that goes follow it.
    await friend.call("POST", `/v1/reports/${mine.id}`, { reason: "name" });

    const account = unique("google");
    await found.google(account);
    const asked = await mine.google(account);
    const done = await mine.resolve(asked.body.ticket, "merge", "found");
    expect(done.body).toMatchObject({ profile: { id: found.id, name: "Found" }, leftOut: 1 });
    expect((await mine.save()).body.id).toBe(found.id);
    expect(await state(found.id, friend.id)).toBe("friends");
    expect(await state(friend.id, found.id)).toBe("friends");
    expect(await state(found.id, late.id)).toBeNull();
    expect(await state(late.id, found.id)).toBeNull();
    expect(await state(late.id, mine.id)).toBeNull();
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM friends WHERE profile = ? AND state = 'friends'").bind(found.id).first("n")).toBe(MAX_FRIENDS);
    expect(await relayEnv.DB.prepare("SELECT reported FROM reports WHERE reporter = ?").bind(friend.id).first("reported")).toBe(found.id);
  });

  it("keeps a suspension through a switch and a merge", async () => {
    const banned = await phone();
    const account = unique("google");
    await banned.google(account);
    await relayEnv.DB.prepare("INSERT INTO bans (pid, since) VALUES (?, 1)").bind(banned.pid).run();
    expect((await banned.google(account)).status).toBe(403);

    const fresh = await phone();
    const asked = await fresh.google(account);
    await fresh.resolve(asked.body.ticket, "merge", "mine");
    expect((await fresh.save()).status).toBe(403);
  });
});

describe("deleting a profile", () => {
  it("takes its links with it, so the account can be linked again", async () => {
    const a = await phone();
    const account = unique("google");
    await a.google(account);
    const challenge = await newChallenge();
    await a.link("apple", { challenge, authorizationCode: "c2", identityToken: await token(appleKeys, { iss: "https://appleid.apple.com", aud: BUNDLE, sub: unique("apple"), nonce: challenge }) });
    expect((await a.call("DELETE", "/v1/profile")).status).toBe(200);
    expect(appleCalls.at(-1)?.url).toBe("https://appleid.apple.com/auth/revoke");
    expect(await relayEnv.DB.prepare("SELECT count(*) AS n FROM links WHERE profile = ?").bind(a.id).first("n")).toBe(0);
    const b = await phone();
    expect((await b.google(account)).body.linked).toBe(true);
  });
});
