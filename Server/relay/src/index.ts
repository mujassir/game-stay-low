// Stay Low relay (#62): player identity (App Attest) and room WebSockets for online
// multiplayer. See README.md for the HTTP API and the wire protocol.

import { APPLE_APP_ATTEST_ROOT_PEM } from "./appleRoot";
import { AttestError, verifyAttestation, type AttestEnvironment } from "./appAttest";
import { fromBase64, sha256, toBase64Url, utf8 } from "./bytes";
import { pemToDer } from "./der";
import type { Env } from "./env";
import { checkChallenge, checkToken, makeChallenge, makeToken } from "./token";

export { Room } from "./room";
export { PlayerKey } from "./playerKey";

/** Room codes as the app makes them: 3 letters then 3 digits, no look-alikes. */
export const ROOM_CODE = /^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$/;
const MAX_BODY = 32 * 1024;

let appleRoot: Uint8Array | undefined;

export default {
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
      if (path === "/v1/player/dev" && request.method === "POST") return await devPlayer(request, env);
      const room = /^\/v1\/rooms\/([A-Za-z0-9]+)$/.exec(path);
      if (room && request.method === "GET") return await openRoom(request, env, room[1].toUpperCase(), url);
      return json({ error: "not found" }, {}, 404);
    } catch (error) {
      if (error instanceof BadRequest) return json({ error: error.message }, {}, 400);
      console.error("relay error", error instanceof Error ? error.message : "unknown");
      return json({ error: "server error" }, {}, 500);
    }
  },
} satisfies ExportedHandler<Env>;

class BadRequest extends Error {}

async function readJson(request: Request): Promise<Record<string, unknown>> {
  const length = Number(request.headers.get("Content-Length") ?? 0);
  if (length > MAX_BODY) throw new BadRequest("body too large");
  const text = await request.text();
  if (text.length > MAX_BODY) throw new BadRequest("body too large");
  try {
    const body = JSON.parse(text);
    if (body && typeof body === "object") return body as Record<string, unknown>;
  } catch {
    // Falls through.
  }
  throw new BadRequest("expected a JSON object");
}

function string(body: Record<string, unknown>, key: string, max = MAX_BODY): string {
  const value = body[key];
  if (typeof value !== "string" || value.length === 0 || value.length > max) throw new BadRequest(`missing ${key}`);
  return value;
}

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

/** POST /v1/player/dev {deviceId}: simulators, on staging and local dev only. */
async function devPlayer(request: Request, env: Env): Promise<Response> {
  if (env.ALLOW_DEV_PLAYERS !== "true") return json({ error: "not available" }, {}, 403);
  const deviceId = string(await readJson(request), "deviceId", 100);
  const pid = "dev-" + toBase64Url((await sha256(utf8(deviceId))).subarray(0, 9));
  return json({ playerId: pid, ...(await makeToken(env.TOKEN_SECRET, pid, "dev")) });
}

/** GET /v1/rooms/<CODE>?role=host|guest, upgraded to a WebSocket, with the player's token. */
async function openRoom(request: Request, env: Env, code: string, url: URL): Promise<Response> {
  if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return json({ error: "expected a WebSocket" }, {}, 426);
  if (!ROOM_CODE.test(code)) return json({ error: "bad room code" }, {}, 400);
  const role = url.searchParams.get("role");
  if (role !== "host" && role !== "guest") return json({ error: "role must be host or guest" }, {}, 400);
  // A header from the app; a query parameter for clients that can't set one.
  const auth = request.headers.get("Authorization");
  const token = auth?.startsWith("Bearer ") ? auth.slice(7) : url.searchParams.get("token");
  const player = token ? await checkToken(env.TOKEN_SECRET, token) : null;
  if (!player) return json({ error: "sign in again" }, {}, 401);
  if (player.kind === "dev" && env.ALLOW_DEV_PLAYERS !== "true") return json({ error: "sign in again" }, {}, 401);

  // Only what the room needs, set here: nothing from the client passes through.
  const headers = new Headers({
    Upgrade: "websocket",
    "X-Relay-Role": role,
    "X-Relay-Player": player.pid,
    "X-Relay-Code": code,
  });
  const room = env.ROOMS.get(env.ROOMS.idFromName(code));
  return room.fetch(new Request("https://room/", { headers }));
}

function environments(env: Env): AttestEnvironment[] {
  return env.ATTEST_ENVIRONMENTS.split(",")
    .map((e) => e.trim())
    .filter((e): e is AttestEnvironment => e === "production" || e === "development");
}

function json(body: unknown, headers: Record<string, string> = {}, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}
