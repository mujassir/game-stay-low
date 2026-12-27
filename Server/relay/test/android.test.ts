import { env, exports } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { sha256, toBase64Url, utf8 } from "../src/bytes";
import type { Env } from "../src/env";
import { registerAndroid } from "../src/index";
import { PlayIntegrity, registerText, renewText, requestHash, type IntegrityPayload } from "../src/playIntegrity";
import { checkToken } from "../src/token";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const relayEnv = env as unknown as Env;
const base = "https://relay.test";
const packageName = "com.mujassir.staylow";
const certificate = toBase64Url(new Uint8Array(32).fill(7));

/** WebCrypto gives r | s; Android's Keystore gives DER. */
function toDer(raw: Uint8Array): Uint8Array {
  const integer = (bytes: Uint8Array) => {
    let at = 0;
    while (at < bytes.length - 1 && bytes[at] === 0) at++;
    const short = [...bytes.subarray(at)];
    if (short[0] & 0x80) short.unshift(0);
    return [2, short.length, ...short];
  };
  const body = [...integer(raw.subarray(0, 32)), ...integer(raw.subarray(32))];
  return Uint8Array.from([0x30, body.length, ...body]);
}

/** A phone with a key in its Keystore. */
class Phone {
  constructor(private readonly key: CryptoKeyPair, readonly spki: Uint8Array) {}
  static async make() {
    const key = (await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    return new Phone(key, new Uint8Array((await crypto.subtle.exportKey("spki", key.publicKey)) as ArrayBuffer));
  }
  async sign(text: string) {
    const raw = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, this.key.privateKey, utf8(text));
    return toBase64Url(toDer(new Uint8Array(raw)));
  }
}

async function serviceAccount() {
  const key = (await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true,
    ["sign", "verify"],
  )) as CryptoKeyPair;
  const der = new Uint8Array((await crypto.subtle.exportKey("pkcs8", key.privateKey)) as ArrayBuffer);
  let text = "";
  for (const byte of der) text += String.fromCharCode(byte);
  return { client_email: "relay@test", private_key: `-----BEGIN PRIVATE KEY-----\n${btoa(text)}\n-----END PRIVATE KEY-----\n` };
}
const account = serviceAccount();

/** Google, answering with this verdict; `calls` keeps what it was asked. */
async function google(payload: IntegrityPayload | number, calls: string[] = []) {
  return new PlayIntegrity(packageName, [certificate], await account, async (url, init) => {
    calls.push(url);
    if (url.includes("oauth2")) return Response.json({ access_token: "access", expires_in: 3600 });
    expect(new Headers(init?.headers).get("Authorization")).toBe("Bearer access");
    return typeof payload === "number" ? new Response("{}", { status: payload }) : Response.json({ tokenPayloadExternal: payload });
  });
}

async function challenge(): Promise<string> {
  return ((await (await worker().fetch(`${base}/v1/challenge`)).json()) as { challenge: string }).challenge;
}

async function verdict(text: string, phone: Phone): Promise<IntegrityPayload> {
  return {
    requestDetails: { requestPackageName: packageName, requestHash: await requestHash(text, phone.spki), timestampMillis: String(Date.now()) },
    appIntegrity: { appRecognitionVerdict: "PLAY_RECOGNIZED", packageName, certificateSha256Digest: [certificate] },
    deviceIntegrity: { deviceRecognitionVerdict: ["MEETS_DEVICE_INTEGRITY"] },
  };
}

async function register(phone: Phone, text: string, play: PlayIntegrity | null, signed = registerText(text)) {
  const body = { publicKey: toBase64Url(phone.spki), integrityToken: "token", challenge: text, signature: await phone.sign(signed) };
  return registerAndroid(new Request(base, { method: "POST", body: JSON.stringify(body) }), relayEnv, play);
}

async function renew(phone: Phone, text: string, signed = renewText(text)) {
  return worker().fetch(`${base}/v1/token/android`, {
    method: "POST",
    body: JSON.stringify({ keyId: toBase64Url(await sha256(phone.spki)), challenge: text, signature: await phone.sign(signed) }),
  });
}

const errorOf = async (response: Response) => ((await response.json()) as { error: string }).error;

describe("Android sign-in", () => {
  it("registers a genuine phone, then renews with its key", async () => {
    const phone = await Phone.make();
    const text = await challenge();
    const calls: string[] = [];
    const play = await google(await verdict(text, phone), calls);
    const response = await register(phone, text, play);
    expect(response.status).toBe(200);
    const first = (await response.json()) as { playerId: string; token: string };
    expect(await checkToken("test-secret", first.token)).toMatchObject({ pid: first.playerId, kind: "play" });
    expect(calls[1]).toBe(`https://playintegrity.googleapis.com/v1/${packageName}:decodeIntegrityToken`);

    const again = await challenge();
    const renewed = await renew(phone, again);
    expect(renewed.status).toBe(200);
    const second = (await renewed.json()) as { playerId: string; token: string };
    expect(second.playerId).toBe(first.playerId);
    // The token works like an iPhone's.
    const friends = await worker().fetch(`${base}/v1/friends`, { headers: { Authorization: `Bearer ${second.token}` } });
    expect(friends.status).not.toBe(401);

    // The same answer can't be used twice.
    const replay = await renew(phone, again);
    expect(replay.status).toBe(401);
    expect(await errorOf(replay)).toBe("replayed challenge");
    // Nor the key registered twice.
    const next = await challenge();
    expect((await register(phone, next, await google(await verdict(next, phone)))).status).toBe(409);
  });

  const refusals: [string, string, (p: IntegrityPayload) => void][] = [
    ["another app", "wrong app", (p) => { p.requestDetails!.requestPackageName = "com.other"; }],
    ["another request", "wrong request", (p) => { p.requestDetails!.requestHash = "abc"; }],
    ["an old verdict", "old verdict", (p) => { p.requestDetails!.timestampMillis = Date.now() - 600_000; }],
    ["no time", "old verdict", (p) => { delete p.requestDetails!.timestampMillis; }],
    ["an app not from Play", "app not from Google Play", (p) => { p.appIntegrity!.appRecognitionVerdict = "UNRECOGNIZED_VERSION"; }],
    ["another certificate", "wrong signing certificate", (p) => { p.appIntegrity!.certificateSha256Digest = [toBase64Url(new Uint8Array(32))]; }],
    ["a phone Google doesn't certify", "device not certified", (p) => { p.deviceIntegrity!.deviceRecognitionVerdict = ["MEETS_BASIC_INTEGRITY"]; }],
    ["an empty verdict", "wrong app", (p) => { delete p.requestDetails; }],
  ];
  for (const [name, message, change] of refusals) {
    it(`refuses ${name}`, async () => {
      const phone = await Phone.make();
      const text = await challenge();
      const payload = await verdict(text, phone);
      change(payload);
      const response = await register(phone, text, await google(payload));
      expect(response.status).toBe(401);
      expect(await errorOf(response)).toBe(message);
    });
  }

  it("refuses a verdict made for another phone's key", async () => {
    const [phone, other] = [await Phone.make(), await Phone.make()];
    const text = await challenge();
    const response = await register(other, text, await google(await verdict(text, phone)));
    expect(await errorOf(response)).toBe("wrong request");
  });

  it("refuses a wrong signature or challenge before asking Google", async () => {
    const phone = await Phone.make();
    const text = await challenge();
    const calls: string[] = [];
    const play = await google(await verdict(text, phone), calls);
    // Signed for renewing, not registering.
    expect((await register(phone, text, play, renewText(text))).status).toBe(401);
    expect((await register(phone, "c1.1700000000.abc.def", play)).status).toBe(401);
    expect(calls).toEqual([]);
  });

  it("says try again when Google can't answer, and no when the token is bad", async () => {
    const phone = await Phone.make();
    const text = await challenge();
    expect((await register(phone, text, await google(500))).status).toBe(503);
    expect((await register(phone, text, await google(403))).status).toBe(503);
    expect((await register(phone, text, await google(400))).status).toBe(401);
  });

  it("is off until it is set up", async () => {
    const phone = await Phone.make();
    expect((await register(phone, await challenge(), null)).status).toBe(503);
    const response = await worker().fetch(`${base}/v1/player/android`, { method: "POST", body: "{}" });
    expect(response.status).toBe(503);
  });

  it("doesn't renew an unknown phone or a wrong signature", async () => {
    const phone = await Phone.make();
    expect((await renew(phone, await challenge())).status).toBe(404);
    const text = await challenge();
    await register(phone, text, await google(await verdict(text, phone)));
    const next = await challenge();
    expect((await renew(phone, next, registerText(next))).status).toBe(401);
    expect((await renew(phone, next)).status).toBe(200);
  });
});
