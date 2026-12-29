// Signed, stateless strings: challenges (minutes) and player tokens (weeks). HMAC-SHA256
// with TOKEN_SECRET; nothing is stored for either.

import { bytesEqual, fromBase64, randomBytes, toBase64Url, utf8 } from "./bytes";

export const CHALLENGE_TTL_SECONDS = 300;
export const TOKEN_TTL_SECONDS = 30 * 24 * 3600;

/** "attest": App Attest (iOS). "play": Play Integrity (Android). */
export type TokenKind = "attest" | "play" | "dev";

export interface PlayerToken {
  /** Player id: random, made when the key was registered. Not tied to Game Center. */
  pid: string;
  /** Expiry, Unix seconds. */
  exp: number;
  kind: TokenKind;
}

async function mac(secret: string, text: string): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey("raw", utf8(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, utf8(text)));
}

async function sign(secret: string, body: string): Promise<string> {
  return `${body}.${toBase64Url(await mac(secret, body))}`;
}

/** The signed body, or null when the signature is wrong. */
async function open(secret: string, signed: string): Promise<string | null> {
  const dot = signed.lastIndexOf(".");
  if (dot <= 0) return null;
  const body = signed.slice(0, dot);
  let given: Uint8Array;
  try {
    given = fromBase64(signed.slice(dot + 1));
  } catch {
    return null;
  }
  return bytesEqual(given, await mac(secret, body)) ? body : null;
}

/** Any short text of ours, signed: `open` gives it back only when nobody changed it. */
export const seal = sign;
export const unseal = open;

const nowSeconds = () => Math.floor(Date.now() / 1000);

/** "c1.<issued>.<random>.<mac>": the app attests or asserts over it. */
export async function makeChallenge(secret: string, now = nowSeconds()): Promise<string> {
  return sign(secret, `c1.${now}.${toBase64Url(randomBytes(16))}`);
}

export async function checkChallenge(secret: string, challenge: string, now = nowSeconds()): Promise<boolean> {
  if (challenge.length > 200) return false;
  const body = await open(secret, challenge);
  if (!body) return false;
  const [version, issued] = body.split(".");
  const age = now - Number(issued);
  return version === "c1" && Number.isFinite(age) && age >= -30 && age <= CHALLENGE_TTL_SECONDS;
}

export async function makeToken(secret: string, pid: string, kind: TokenKind, now = nowSeconds()): Promise<{ token: string; expiresAt: number }> {
  const exp = now + TOKEN_TTL_SECONDS;
  const payload: PlayerToken = { pid, exp, kind };
  return { token: await sign(secret, `t1.${toBase64Url(utf8(JSON.stringify(payload)))}`), expiresAt: exp };
}

export async function checkToken(secret: string, token: string, now = nowSeconds()): Promise<PlayerToken | null> {
  if (token.length > 1000) return null;
  const body = await open(secret, token);
  if (!body?.startsWith("t1.")) return null;
  try {
    const payload = JSON.parse(new TextDecoder().decode(fromBase64(body.slice(3)))) as PlayerToken;
    if (typeof payload.pid !== "string" || typeof payload.exp !== "number" || payload.exp < now) return null;
    return payload;
  } catch {
    return null;
  }
}
