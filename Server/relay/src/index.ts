// Stay Low relay (#62): player identity (App Attest) and room WebSockets for online
// multiplayer. See README.md for the HTTP API and the wire protocol.

import { forgetOld } from "./safety";
import { APPLE_APP_ATTEST_ROOT_PEM } from "./appleRoot";
import { AttestError, verifyAttestation, type AttestEnvironment } from "./appAttest";
import { fromBase64, sha256, toBase64Url, utf8 } from "./bytes";
import { pemToDer } from "./der";
import type { Env } from "./env";
import { errorLog } from "./errorLog";
import { BadRequest, json, readJson, string } from "./http";
import {
  IntegrityError,
  IntegrityUnavailable,
  playIntegrityFor,
  registerText,
  requestHash,
  verifyPhoneSignature,
  type PlayIntegrity,
} from "./playIntegrity";
import { handleProfiles } from "./profiles";
import { Sfu, SfuError, type SessionDescription } from "./sfu";
import { checkChallenge, checkToken, makeChallenge, makeToken } from "./token";

export { Room } from "./room";
export { PlayerKey } from "./playerKey";
export { Matchmaker } from "./matchmaker";
export { Inbox } from "./inbox";
import { QUICK_MODES } from "./matchmaker";

/** Room codes as the app makes them: 3 letters then 3 digits, no look-alikes. */
export const ROOM_CODE = /^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$/;

let appleRoot: Uint8Array | undefined;

export default {
  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    await forgetOld(env);
  },

  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname;
    try {
      if (path === "/health") return json({ ok: true });
      if (path === "/v1/challenge" && request.method === "GET") {
        return json({ challenge: await makeChallenge(env.TOKEN_SECRET) }, { "Cache-Control": "no-store" });
      }
      if (path === "/v1/player" && request.method === "POST") return await registerPlayer(request, env);
      if (path === "/v1/token" && request.method === "POST") return await refreshToken(request, env);
      if (path === "/v1/player/android" && request.method === "POST") return await registerAndroid(request, env, playIntegrityFor(env));
      if (path === "/v1/token/android" && request.method === "POST") return await refreshAndroid(request, env);
      if (path === "/v1/player/dev" && request.method === "POST") return await devPlayer(request, env);
      const room = /^\/v1\/rooms\/([A-Za-z0-9]+)$/.exec(path);
      if (room && request.method === "GET") return await openRoom(request, env, room[1].toUpperCase(), url);
      if (path === "/v1/match" && request.method === "GET") return await quickMatch(request, env, url);
      const voice = /^\/v1\/rooms\/([A-Za-z0-9]+)\/voice\/(publish|subscribe|answer|leave)$/.exec(path);
      if (voice && request.method === "POST") {
        return await handleVoice(request, env, voice[1].toUpperCase(), voice[2] as VoiceAction, sfuFor(env));
      }
      const profiles = await handleProfiles(request, env, path, async () => (await player(request, env))?.pid ?? null);
      return profiles ?? json({ error: "not found" }, {}, 404);
    } catch (error) {
      if (error instanceof BadRequest) return json({ error: error.message }, {}, 400);
      if (error instanceof SfuError) {
        errorLog.add(await playerId(request, env, url), "sfu error", error);
        return json({ error: "voice unavailable" }, {}, error.status === 400 ? 400 : 502);
      }
      errorLog.add(await playerId(request, env, url), "relay error", error);
      return json({ error: "server error" }, {}, 500);
    }
  },
} satisfies ExportedHandler<Env>;

function base64(body: Record<string, unknown>, key: string): Uint8Array {
  try {
    return fromBase64(string(body, key));
  } catch (error) {
    if (error instanceof BadRequest) throw error;
    throw new BadRequest(`${key} is not base64`);
  }
}

/** POST /v1/player {keyId, attestation, challenge}: registers an App Attest key. */
async function registerPlayer(request: Request, env: Env): Promise<Response> {
  const body = await readJson(request);
  const challenge = string(body, "challenge", 200);
  const keyId = base64(body, "keyId");
  const attestation = base64(body, "attestation");
  if (keyId.length !== 32) throw new BadRequest("keyId must be 32 bytes");
  if (!(await checkChallenge(env.TOKEN_SECRET, challenge))) return json({ error: "challenge expired" }, {}, 401);
  appleRoot ??= pemToDer(APPLE_APP_ATTEST_ROOT_PEM);
  let attested;
  try {
    attested = await verifyAttestation({
      attestation,
      keyId,
      challenge,
      appId: env.APP_ID,
      environments: environments(env),
      rootDer: appleRoot,
    });
  } catch (error) {
    if (error instanceof AttestError) return json({ error: `attestation rejected: ${error.message}` }, {}, 401);
    throw error;
  }
  const keys = env.PLAYER_KEYS.get(env.PLAYER_KEYS.idFromName(toBase64Url(keyId)));
  const result = await keys.register(attested.spki, attested.environment);
  if (!result.ok) return json({ error: result.reason }, {}, 409);
  return json({ playerId: result.pid, ...(await makeToken(env.TOKEN_SECRET, result.pid, "attest")) });
}

/** POST /v1/token {keyId, assertion, challenge}: a new token for a registered key. */
async function refreshToken(request: Request, env: Env): Promise<Response> {
  const body = await readJson(request);
  const challenge = string(body, "challenge", 200);
  const keyId = base64(body, "keyId");
  const assertion = base64(body, "assertion");
  if (keyId.length !== 32) throw new BadRequest("keyId must be 32 bytes");
  if (!(await checkChallenge(env.TOKEN_SECRET, challenge))) return json({ error: "challenge expired" }, {}, 401);
  const keys = env.PLAYER_KEYS.get(env.PLAYER_KEYS.idFromName(toBase64Url(keyId)));
  const result = await keys.assert(assertion, challenge);
  if (!result.ok) return json({ error: result.reason }, {}, result.reason === "unknown key" ? 404 : 401);
  return json({ playerId: result.pid, ...(await makeToken(env.TOKEN_SECRET, result.pid, "attest")) });
}

/** An Android key's object: apart from App Attest's, which are named by the key id alone. */
function androidKey(env: Env, keyId: Uint8Array) {
  return env.PLAYER_KEYS.get(env.PLAYER_KEYS.idFromName(`android:${toBase64Url(keyId)}`));
}

/**
 * POST /v1/player/android {publicKey, integrityToken, challenge, signature}: registers an Android
 * phone's key. Play Integrity vouches for the app and phone, for this challenge and this key only.
 */
export async function registerAndroid(request: Request, env: Env, play: PlayIntegrity | null): Promise<Response> {
  if (!play) return json({ error: "not available" }, {}, 503);
  const body = await readJson(request);
  const challenge = string(body, "challenge", 200);
  const spki = base64(body, "publicKey");
  const signature = base64(body, "signature");
  const integrityToken = string(body, "integrityToken", 16 * 1024);
  // A P-256 public key, as SubjectPublicKeyInfo.
  if (spki.length !== 91) throw new BadRequest("publicKey must be a P-256 key");
  if (!(await checkChallenge(env.TOKEN_SECRET, challenge))) return json({ error: "challenge expired" }, {}, 401);
  if (!(await verifyPhoneSignature(spki, signature, registerText(challenge)))) {
    return json({ error: "signature check failed" }, {}, 401);
  }
  try {
    await play.verify(integrityToken, await requestHash(challenge, spki));
  } catch (error) {
    if (error instanceof IntegrityError) return json({ error: error.message }, {}, 401);
    if (error instanceof IntegrityUnavailable) {
      errorLog.add(await playerId(request, env), "play integrity", error);
      return json({ error: "try again in a moment" }, {}, 503);
    }
    throw error;
  }
  const result = await androidKey(env, await sha256(spki)).register(spki, "play");
  if (!result.ok) return json({ error: result.reason }, {}, 409);
  return json({ playerId: result.pid, ...(await makeToken(env.TOKEN_SECRET, result.pid, "play")) });
}

/** POST /v1/token/android {keyId, challenge, signature}: a new token for a registered phone. */
async function refreshAndroid(request: Request, env: Env): Promise<Response> {
  const body = await readJson(request);
  const challenge = string(body, "challenge", 200);
  const keyId = base64(body, "keyId");
  const signature = base64(body, "signature");
  if (keyId.length !== 32) throw new BadRequest("keyId must be 32 bytes");
  if (!(await checkChallenge(env.TOKEN_SECRET, challenge))) return json({ error: "challenge expired" }, {}, 401);
  const result = await androidKey(env, keyId).renew(signature, challenge);
  if (!result.ok) return json({ error: result.reason }, {}, result.reason === "unknown key" ? 404 : 401);
  return json({ playerId: result.pid, ...(await makeToken(env.TOKEN_SECRET, result.pid, "play")) });
}

/** POST /v1/player/dev {deviceId}: simulators, on staging and local dev only. */
async function devPlayer(request: Request, env: Env): Promise<Response> {
  if (env.ALLOW_DEV_PLAYERS !== "true") return json({ error: "not available" }, {}, 403);
  const deviceId = string(await readJson(request), "deviceId", 100);
  const pid = "dev-" + toBase64Url((await sha256(utf8(deviceId))).subarray(0, 9));
  return json({ playerId: pid, ...(await makeToken(env.TOKEN_SECRET, pid, "dev")) });
}

/** The signed-in player from `Authorization: Bearer <token>`. */
async function player(request: Request, env: Env, url?: URL) {
  const auth = request.headers.get("Authorization");
  const token = auth?.startsWith("Bearer ") ? auth.slice(7) : url?.searchParams.get("token");
  const player = token ? await checkToken(env.TOKEN_SECRET, token) : null;
  if (!player || (player.kind === "dev" && env.ALLOW_DEV_PLAYERS !== "true")) return null;
  return player;
}

/** Whose error it is, for the error log's limits: the player ID and nothing else about the phone. */
async function playerId(request: Request, env: Env, url?: URL): Promise<string> {
  const known = await player(request, env, url).catch(() => null);
  return known?.pid ?? "no player yet";
}

export type VoiceAction = "publish" | "subscribe" | "answer" | "leave";

function sfuFor(env: Env): Sfu | null {
  return env.REALTIME_APP_ID && env.REALTIME_APP_SECRET ? new Sfu(env.REALTIME_APP_ID, env.REALTIME_APP_SECRET) : null;
}

const SESSION_ID = /^[A-Za-z0-9_-]{1,128}$/;
const MEMBER_ID = /^[A-Za-z0-9_-]{1,64}$/;
const MAX_SDP = 24 * 1024;

function description(body: Record<string, unknown>, key: string, type: "offer" | "answer"): SessionDescription {
  return { type, sdp: string(body, key, MAX_SDP) };
}

function sessionId(body: Record<string, unknown>, key: string): string {
  const value = string(body, key, 128);
  if (!SESSION_ID.test(value)) throw new BadRequest(`bad ${key}`);
  return value;
}

/**
 * POST /v1/rooms/<CODE>/voice/<action>, with the player's token (#63). Only players in the
 * room may talk or listen, and only to the room's own sessions.
 *   publish    {offer, mid, member}     → {session, answer}       our mic, a new session
 *   subscribe  {session, publishers[]}  → {offer?, tracks[{session, mid}]}
 *   answer     {session, answer}        → {}                      our answer to that offer
 *   leave      {}                       → {}
 */
export async function handleVoice(request: Request, env: Env, code: string, action: VoiceAction, sfu: Sfu | null): Promise<Response> {
  if (!ROOM_CODE.test(code)) return json({ error: "bad room code" }, {}, 400);
  const me = await player(request, env);
  if (!me) return json({ error: "sign in again" }, {}, 401);
  if (!sfu) return json({ error: "voice is off" }, {}, 503);
  const room = env.ROOMS.get(env.ROOMS.idFromName(code));
  const body = action === "leave" ? {} : await readJson(request);

  switch (action) {
    case "publish": {
      const member = string(body, "member", 64);
      if (!MEMBER_ID.test(member)) throw new BadRequest("bad member");
      const mid = string(body, "mid", 16);
      if (!(await room.voiceMember(me.pid))) return json({ error: "not in this room" }, {}, 403);
      const published = await sfu.publish(description(body, "offer", "offer"), mid);
      if (!(await room.voicePublished(me.pid, member, published.session))) return json({ error: "not in this room" }, {}, 403);
      return json({ session: published.session, answer: published.answer.sdp });
    }
    case "subscribe": {
      const session = sessionId(body, "session");
      const asked = Array.isArray(body.publishers) ? body.publishers.filter((p): p is string => typeof p === "string" && SESSION_ID.test(p)) : [];
      if (asked.length === 0 || asked.length > 8) throw new BadRequest("publishers");
      const check = await room.voiceCheck(me.pid, session, asked);
      if (!check.ok) return json({ error: "not your session" }, {}, 403);
      if (check.publishers.length === 0) return json({ tracks: [] });
      const result = await sfu.subscribe(session, check.publishers);
      return json({ offer: result.offer?.sdp, tracks: result.tracks });
    }
    case "answer": {
      const session = sessionId(body, "session");
      const check = await room.voiceCheck(me.pid, session, []);
      if (!check.ok) return json({ error: "not your session" }, {}, 403);
      await sfu.answer(session, description(body, "answer", "answer"));
      return json({});
    }
    case "leave":
      await room.voiceLeave(me.pid);
      return json({});
  }
}

/**
 * GET /v1/match?mode=<MatchMode>&v=<protocol>, upgraded to a WebSocket, with the player's
 * token (#64): wait in that queue until grouped. See matchmaker.ts for the events.
 */
async function quickMatch(request: Request, env: Env, url: URL): Promise<Response> {
  if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return json({ error: "expected a WebSocket" }, {}, 426);
  const mode = url.searchParams.get("mode") ?? "";
  const version = url.searchParams.get("v") ?? "";
  if (!QUICK_MODES[mode]) return json({ error: "unknown mode" }, {}, 400);
  if (!/^[0-9]{1,4}$/.test(version)) return json({ error: "bad version" }, {}, 400);
  const signedIn = await player(request, env, url);
  if (!signedIn) return json({ error: "sign in again" }, {}, 401);
  const queue = env.MATCHMAKER.get(env.MATCHMAKER.idFromName(`${mode}:v${version}`));
  const headers = new Headers({ Upgrade: "websocket", "X-Relay-Player": signedIn.pid, "X-Relay-Mode": mode });
  return queue.fetch(new Request("https://matchmaker/", { headers }));
}

/** GET /v1/rooms/<CODE>?role=host|guest, upgraded to a WebSocket, with the player's token. */
async function openRoom(request: Request, env: Env, code: string, url: URL): Promise<Response> {
  if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return json({ error: "expected a WebSocket" }, {}, 426);
  if (!ROOM_CODE.test(code)) return json({ error: "bad room code" }, {}, 400);
  const role = url.searchParams.get("role");
  if (role !== "host" && role !== "guest") return json({ error: "role must be host or guest" }, {}, 400);
  // The player's id in the game, so the others know whose player ID is whose.
  const member = url.searchParams.get("member") ?? "";
  if (member && !MEMBER_ID.test(member)) return json({ error: "bad member" }, {}, 400);
  // A header from the app; a query parameter for clients that can't set one.
  const signedIn = await player(request, env, url);
  if (!signedIn) return json({ error: "sign in again" }, {}, 401);

  // Only what the room needs, set here: nothing from the client passes through.
  const headers = new Headers({
    Upgrade: "websocket",
    "X-Relay-Role": role,
    "X-Relay-Player": signedIn.pid,
    "X-Relay-Code": code,
    "X-Relay-Member": member,
    "X-Relay-Copies": url.searchParams.get("copies") === "1" ? "1" : "",
  });
  const room = env.ROOMS.get(env.ROOMS.idFromName(code));
  return room.fetch(new Request("https://room/", { headers }));
}

function environments(env: Env): AttestEnvironment[] {
  return env.ATTEST_ENVIRONMENTS.split(",")
    .map((e) => e.trim())
    .filter((e): e is AttestEnvironment => e === "production" || e === "development");
}
