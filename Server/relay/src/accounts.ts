// Proof that a player owns an account somewhere else, for linking it to their profile
// (src/links.ts): Game Center, Sign in with Apple, Play Games and Google. Each check ends
// in that account's own ID there, which the relay only keeps as a keyed hash.
// Email is checked with a code of our own, in links.ts.

import { concat, fromBase64, toBase64Url, utf8 } from "./bytes";
import { parseDer, pemToDer } from "./der";
import type { Env } from "./env";
import { jwtBody, type Fetch } from "./googleAccess";
import { BadRequest, string } from "./http";
import { checkChallenge } from "./token";

export const PROVIDERS = ["gamecenter", "apple", "playgames", "google", "email"] as const;
export type Provider = (typeof PROVIDERS)[number];

/** The proof is wrong, old or for another app. */
export class LinkRefused extends Error {}
/** Apple or Google couldn't be reached. */
export class LinkUnavailable extends Error {}

const APPLE = "https://appleid.apple.com";
const APPLE_KEYS = `${APPLE}/auth/keys`;
const GOOGLE_KEYS = "https://www.googleapis.com/oauth2/v3/certs";
const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];
const GOOGLE_TOKEN = "https://oauth2.googleapis.com/token";
const PLAY_GAMES_ME = "https://www.googleapis.com/games/v1/players/me";
/** Where Apple keeps the certificates that sign Game Center identities. */
const GAME_CENTER_HOST = "static.gc.apple.com";
const GAME_CENTER_MS = 60 * 60 * 1000;
const KEYS_MS = 60 * 60 * 1000;

const list = (text?: string) => (text ?? "").split(",").map((part) => part.trim()).filter(Boolean);

/** "KMW97A6XG2.com.mujassir.staylow" → the team and the app. */
const teamId = (env: Env) => env.APP_ID.slice(0, env.APP_ID.indexOf("."));
const bundleId = (env: Env) => env.APP_ID.slice(env.APP_ID.indexOf(".") + 1);

/** The kinds of account this relay can link: each is off until its settings are there (README, "Linked accounts"). */
export function methods(env: Env): Provider[] {
  if (!env.LINK_SECRET) return [];
  const on: Record<Provider, boolean> = {
    gamecenter: true,
    apple: true,
    playgames: Boolean(env.PLAY_GAMES_CLIENT_ID && env.PLAY_GAMES_CLIENT_SECRET),
    google: list(env.GOOGLE_CLIENT_IDS).length > 0,
    email: Boolean(env.EMAIL && env.EMAIL_FROM),
  };
  return PROVIDERS.filter((provider) => on[provider]);
}

/** An account that was proven: its ID with its provider, and what to show the player of it. */
export interface Proven {
  id: string;
  label: string | null;
}

/** "mujassir@gmail.com" as "mu•••r@gmail.com": enough to know which address, without keeping it. */
export function maskEmail(email: string): string {
  const at = email.lastIndexOf("@");
  const name = [...email.slice(0, at)];
  const shown = name.length <= 2 ? name[0] : name.length <= 4 ? name[0] + "•••" + name[name.length - 1] : name[0] + name[1] + "•••" + name[name.length - 1];
  return (name.length <= 2 ? shown + "•••" : shown) + email.slice(at);
}

/** A name as the provider or the app gave it, for the player's own eyes only. */
export function cleanLabel(text: unknown): string | null {
  if (typeof text !== "string") return null;
  const label = text.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, 60).trim();
  return label.length > 0 ? label : null;
}

const emailLabel = (email: unknown) => (typeof email === "string" && /^[^\s@]+@[^\s@]+$/.test(email) && email.length <= 254 ? maskEmail(email.toLowerCase()) : null);

/** The account from what the app sent. Throws LinkRefused or LinkUnavailable. */
export async function prove(provider: Exclude<Provider, "email">, body: Record<string, unknown>, env: Env, fetchImpl: Fetch = fetch): Promise<Proven> {
  switch (provider) {
    case "apple": return apple(body, env, fetchImpl);
    case "google": return google(body, env, fetchImpl);
    case "playgames": return playGames(body, env, fetchImpl);
    case "gamecenter": return gameCenter(body, env, fetchImpl);
  }
}

// MARK: Signed tokens (Apple, Google)

interface Claims {
  iss?: unknown;
  aud?: unknown;
  sub?: unknown;
  exp?: unknown;
  nonce?: unknown;
  email?: unknown;
  /** Apple: the address is one of its relay addresses (Hide My Email). */
  is_private_email?: unknown;
}

const keySets = new Map<string, { keys: (JsonWebKey & { kid?: string })[]; fetched: number }>();

async function signingKey(url: string, kid: string, fetchImpl: Fetch): Promise<JsonWebKey> {
  let set = keySets.get(url);
  const known = () => set?.keys.find((key) => key.kid === kid);
  // They change their keys now and then: an unknown one means ask again.
  if (!set || set.fetched < Date.now() - KEYS_MS || !known()) {
    const response = await fetchImpl(url).catch(() => null);
    if (!response?.ok) throw new LinkUnavailable(`keys ${response?.status ?? "unreachable"}`);
    set = { keys: ((await response.json()) as { keys: JsonWebKey[] }).keys ?? [], fetched: Date.now() };
    keySets.set(url, set);
  }
  const key = known();
  if (!key) throw new LinkRefused("unknown signing key");
  return key;
}

/** The claims of an RS256 token signed by one of the keys at `keysUrl`, and not expired. */
async function signedClaims(token: string, keysUrl: string, fetchImpl: Fetch): Promise<Claims> {
  const parts = token.split(".");
  if (parts.length !== 3) throw new LinkRefused("not a token");
  let header: { alg?: unknown; kid?: unknown };
  let claims: Claims;
  let signature: Uint8Array;
  try {
    const read = (part: string) => JSON.parse(new TextDecoder().decode(fromBase64(part)));
    header = read(parts[0]);
    claims = read(parts[1]);
    signature = fromBase64(parts[2]);
  } catch {
    throw new LinkRefused("not a token");
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string") throw new LinkRefused("unexpected token kind");
  const jwk = await signingKey(keysUrl, header.kid, fetchImpl);
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  if (!(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, utf8(`${parts[0]}.${parts[1]}`)))) throw new LinkRefused("bad signature");
  if (typeof claims.exp !== "number" || claims.exp < Date.now() / 1000 - 30) throw new LinkRefused("token expired");
  if (typeof claims.sub !== "string" || claims.sub.length === 0 || claims.sub.length > 255) throw new LinkRefused("no account");
  return claims;
}

/** The token was made for this sign-in: the app put our challenge in as its nonce. */
async function madeForUs(body: Record<string, unknown>, claims: Claims, env: Env): Promise<void> {
  const challenge = string(body, "challenge", 200);
  if (!(await checkChallenge(env.TOKEN_SECRET, challenge))) throw new LinkRefused("challenge expired");
  if (claims.nonce !== challenge) throw new LinkRefused("token is for another sign-in");
}

/** {identityToken, challenge, authorizationCode?}: Sign in with Apple. */
async function apple(body: Record<string, unknown>, env: Env, fetchImpl: Fetch): Promise<Proven> {
  const claims = await signedClaims(string(body, "identityToken", 8192), APPLE_KEYS, fetchImpl);
  if (claims.iss !== APPLE || claims.aud !== bundleId(env)) throw new LinkRefused("token is for another app");
  await madeForUs(body, claims, env);
  const hidden = claims.is_private_email === true || claims.is_private_email === "true";
  return { id: claims.sub as string, label: hidden ? "Hidden email" : emailLabel(claims.email) };
}

/** {idToken, challenge}: Sign in with Google, on either kind of phone. */
async function google(body: Record<string, unknown>, env: Env, fetchImpl: Fetch): Promise<Proven> {
  const claims = await signedClaims(string(body, "idToken", 8192), GOOGLE_KEYS, fetchImpl);
  if (!GOOGLE_ISSUERS.includes(claims.iss as string) || !list(env.GOOGLE_CLIENT_IDS).includes(claims.aud as string)) {
    throw new LinkRefused("token is for another app");
  }
  await madeForUs(body, claims, env);
  return { id: claims.sub as string, label: emailLabel(claims.email) };
}

// MARK: Sign in with Apple's own server calls

/** Our pass for Apple's token calls: signed with the Sign in with Apple key. Null while the key isn't set. */
async function applePass(env: Env): Promise<string | null> {
  if (!env.APPLE_SIGNIN_KEY || !env.APPLE_SIGNIN_KEY_ID) return null;
  const now = Math.floor(Date.now() / 1000);
  const text = jwtBody({ alg: "ES256", kid: env.APPLE_SIGNIN_KEY_ID }, { iss: teamId(env), iat: now, exp: now + 300, aud: APPLE, sub: bundleId(env) });
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(env.APPLE_SIGNIN_KEY), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const signature = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, utf8(text)));
  return `${text}.${toBase64Url(signature)}`;
}

const form = (fields: Record<string, string>): RequestInit => ({
  method: "POST",
  headers: { "Content-Type": "application/x-www-form-urlencoded" },
  body: new URLSearchParams(fields).toString(),
});

/** Trades the app's one-time code for a refresh token, kept only to revoke it later. Null when that can't be done now. */
export async function appleRefreshToken(env: Env, code: string, fetchImpl: Fetch = fetch): Promise<string | null> {
  const pass = await applePass(env);
  if (!pass) return null;
  const response = await fetchImpl(`${APPLE}/auth/token`, form({ client_id: bundleId(env), client_secret: pass, grant_type: "authorization_code", code })).catch(() => null);
  if (!response?.ok) return null;
  const { refresh_token: refresh } = (await response.json()) as { refresh_token?: unknown };
  return typeof refresh === "string" && refresh.length <= 2000 ? refresh : null;
}

/** Tells Apple the player no longer uses Sign in with Apple here, as its rules ask when a link or profile goes. */
export async function appleRevoke(env: Env, refresh: string, fetchImpl: Fetch = fetch): Promise<void> {
  const pass = await applePass(env);
  if (!pass) return;
  await fetchImpl(`${APPLE}/auth/revoke`, form({ client_id: bundleId(env), client_secret: pass, token: refresh, token_type_hint: "refresh_token" })).catch(() => null);
}

// MARK: Play Games

/** {serverAuthCode}: the one-time code Play Games gives the app for its server. */
async function playGames(body: Record<string, unknown>, env: Env, fetchImpl: Fetch): Promise<Proven> {
  const code = string(body, "serverAuthCode", 2000);
  const trade = await fetchImpl(
    GOOGLE_TOKEN,
    form({ client_id: env.PLAY_GAMES_CLIENT_ID!, client_secret: env.PLAY_GAMES_CLIENT_SECRET!, grant_type: "authorization_code", code, redirect_uri: "" }),
  ).catch(() => null);
  if (!trade) throw new LinkUnavailable("google unreachable");
  if (trade.status >= 500) throw new LinkUnavailable(`google ${trade.status}`);
  if (!trade.ok) throw new LinkRefused("code refused");
  const { access_token: access } = (await trade.json()) as { access_token?: unknown };
  if (typeof access !== "string") throw new LinkRefused("code refused");
  const me = await fetchImpl(PLAY_GAMES_ME, { headers: { Authorization: `Bearer ${access}` } }).catch(() => null);
  if (!me || me.status >= 500) throw new LinkUnavailable("play games unreachable");
  if (!me.ok) throw new LinkRefused("no play games player");
  const { playerId, displayName } = (await me.json()) as { playerId?: unknown; displayName?: unknown };
  if (typeof playerId !== "string" || playerId.length === 0 || playerId.length > 255) throw new LinkRefused("no play games player");
  return { id: playerId, label: cleanLabel(displayName) };
}

// MARK: Game Center

const certificateKeys = new Map<string, CryptoKey>();

/** The public key in an X.509 certificate, whatever its kind. */
export function certificateSpki(der: Uint8Array): Uint8Array {
  const fields = parseDer(der).children[0]?.children ?? [];
  // version [0], serialNumber, signature, issuer, validity, subject, subjectPublicKeyInfo.
  const spki = fields[fields[0]?.tag === 0xa0 ? 6 : 5];
  if (!spki || spki.tag !== 0x30) throw new Error("cert: no key");
  return spki.raw;
}

async function gameCenterKey(url: string, fetchImpl: Fetch): Promise<CryptoKey> {
  const cached = certificateKeys.get(url);
  if (cached) return cached;
  const response = await fetchImpl(url).catch(() => null);
  if (!response?.ok) throw new LinkUnavailable(`game center key ${response?.status ?? "unreachable"}`);
  let key: CryptoKey;
  try {
    const spki = certificateSpki(new Uint8Array(await response.arrayBuffer()));
    key = await crypto.subtle.importKey("spki", spki, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  } catch {
    throw new LinkRefused("bad game center key");
  }
  if (certificateKeys.size >= 8) certificateKeys.clear();
  certificateKeys.set(url, key);
  return key;
}

function bytes(body: Record<string, unknown>, key: string): Uint8Array {
  try {
    return fromBase64(string(body, key, 2000));
  } catch (error) {
    if (error instanceof BadRequest) throw error;
    throw new BadRequest(`${key} is not base64`);
  }
}

/**
 * {playerId, publicKeyUrl, signature, salt, timestamp, name?}: what GameKit's
 * fetchItems(forIdentityVerificationSignature:) gives, with the player's teamPlayerID.
 * Apple signs the ID, our bundle ID, the time and the salt together. `name` is the player's
 * Game Center name as the app says it: not signed, and only ever shown back to them.
 */
async function gameCenter(body: Record<string, unknown>, env: Env, fetchImpl: Fetch): Promise<Proven> {
  const playerId = string(body, "playerId", 255);
  const signature = bytes(body, "signature");
  const salt = bytes(body, "salt");
  const timestamp = body.timestamp;
  if (typeof timestamp !== "number" || !Number.isSafeInteger(timestamp) || timestamp < 0) throw new BadRequest("bad timestamp");
  if (Math.abs(Date.now() - timestamp) > GAME_CENTER_MS) throw new LinkRefused("old signature");
  let url: URL;
  try {
    url = new URL(string(body, "publicKeyUrl", 500));
  } catch (error) {
    if (error instanceof BadRequest) throw error;
    throw new BadRequest("bad publicKeyUrl");
  }
  // Only Apple can put a certificate there: that is what makes the key Apple's.
  if (url.protocol !== "https:" || url.hostname !== GAME_CENTER_HOST) throw new LinkRefused("not Apple's key");
  const key = await gameCenterKey(url.href, fetchImpl);
  const time = new Uint8Array(8);
  new DataView(time.buffer).setBigUint64(0, BigInt(timestamp));
  const signed = concat(utf8(playerId), utf8(bundleId(env)), time, salt);
  if (!(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, signed))) throw new LinkRefused("bad signature");
  return { id: playerId, label: cleanLabel(body.name) };
}
