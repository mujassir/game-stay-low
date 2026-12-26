// Push notifications: game invites and friend requests for players without the game open, straight
// to Apple (APNs) and Google (FCM). An open app hides them, as it hears of both on its live line.
// Each service is off until its keys are set: see README.md, "Push notifications".

import { waitUntil } from "cloudflare:workers";
import { toBase64Url, utf8 } from "./bytes";
import { pemToDer } from "./der";
import type { Env } from "./env";
import { errorLog } from "./errorLog";
import { GoogleAccess, jwtBody, type Fetch, type ServiceAccount } from "./googleAccess";
import { BadRequest, json, readJson, string } from "./http";

const MINUTE_MS = 60_000;
const DAY_MS = 24 * 60 * MINUTE_MS;

/** `invite`: into a game. `request`: to be friends. `accepted`: they said yes to ours. */
export type PushKind = "invite" | "request" | "accepted";

/** How long after one the same player can cause another like it for the same person. */
const AGAIN_MS: Record<PushKind, number> = { invite: MINUTE_MS, request: DAY_MS, accepted: DAY_MS };
/** Players one player can cause a notification for in an hour. */
export const MAX_AN_HOUR = 20;
/** Apps save their token again every week; one this old belongs to a phone without the game. */
export const TOKEN_DAYS = 60;
/** Phones on one profile. */
const MAX_PHONES = 8;
/** Apple refuses passes older than an hour, and new ones made within 20 minutes. */
const PASS_MS = 40 * MINUTE_MS;

const PLATFORMS: Record<string, RegExp> = {
  apns: /^[0-9a-f]{64,200}$/,
  "apns-sandbox": /^[0-9a-f]{64,200}$/,
  fcm: /^[A-Za-z0-9_:-]{20,1000}$/,
};

/** PUT /v1/push {platform, token, invites, friends, strangers}: where to reach this phone, and about what. */
export async function savePush(request: Request, env: Env, pid: string): Promise<Response> {
  const body = await readJson(request);
  const platform = string(body, "platform", 20);
  const token = string(body, "token", 1000);
  if (!Object.hasOwn(PLATFORMS, platform)) throw new BadRequest("bad platform");
  if (!PLATFORMS[platform].test(token)) throw new BadRequest("bad token");
  const wants = ["invites", "friends", "strangers"].map((key) => {
    if (typeof body[key] !== "boolean") throw new BadRequest(`bad ${key}`);
    return Number(body[key]);
  });
  await env.DB.batch([
    // The same phone after a reinstall has a new player id.
    env.DB.prepare("DELETE FROM push_tokens WHERE token = ? AND pid != ?").bind(token, pid),
    env.DB.prepare("INSERT OR REPLACE INTO push_tokens (pid, platform, token, invites, friends, strangers, updated) VALUES (?, ?, ?, ?, ?, ?, ?)")
      .bind(pid, platform, token, ...wants, Date.now()),
  ]);
  return json({});
}

/** DELETE /v1/push: no more notifications on this phone. */
export async function forgetPush(env: Env, pid: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM push_tokens WHERE pid = ?").bind(pid).run();
  return json({});
}

/** A profile goes: its phones and what it caused. Before `devices`, which says which phones are its. */
export const deletePushes = (env: Env, profile: string) => [
  env.DB.prepare("DELETE FROM push_tokens WHERE pid IN (SELECT pid FROM devices WHERE profile = ?)").bind(profile),
  env.DB.prepare("DELETE FROM pushes WHERE profile = ?1 OR sender = ?1").bind(profile),
];

/** Past their time. */
export const forgetPushes = (env: Env, now: number) => [
  env.DB.prepare("DELETE FROM push_tokens WHERE updated < ?").bind(now - TOKEN_DAYS * DAY_MS),
  env.DB.prepare("DELETE FROM pushes WHERE sent < ?").bind(now - DAY_MS),
];

/** After the answer to whoever caused it: they don't wait, and it can't fail for them. `until`: when it's too late to show, in ms. */
export function push(env: Env, to: string, from: string, kind: PushKind, until: number): void {
  waitUntil(sendPush(env, to, from, kind, until).catch((error: unknown) => errorLog.add(from, "push error", error)));
}

interface Phone {
  pid: string;
  platform: string;
  token: string;
}

interface Message {
  kind: PushKind;
  /** The sender's public ID and name. */
  from: string;
  name: string;
  title: string;
  body: string;
  until: number;
}

const WORDS: Record<PushKind, (name: string) => [title: string, body: string]> = {
  invite: (name) => [`${name} invites you to play`, "Tap to join the game."],
  request: (name) => [`${name} wants to be friends`, "Tap to answer."],
  accepted: (name) => [`You and ${name} are friends now`, "Invite them to a game."],
};

export async function sendPush(env: Env, to: string, from: string, kind: PushKind, until: number, fetchImpl: Fetch = (input, init) => fetch(input, init)): Promise<void> {
  const apple = appleSender(env);
  const google = googleSender(env, fetchImpl);
  if (!apple && !google) return;
  const now = Date.now();
  const sender = await env.DB.prepare(
    `SELECT coalesce(f.nickname, p.name) AS name, f.friend IS NOT NULL AS friend FROM profiles p
     LEFT JOIN friends f ON f.profile = ?1 AND f.friend = p.id AND f.state = 'friends' WHERE p.id = ?2`,
  )
    .bind(to, from)
    .first<{ name: string; friend: number }>();
  if (!sender) return;
  const wanted = kind !== "invite" ? "friends" : sender.friend === 1 ? "invites" : "strangers";
  const phones = await env.DB.prepare(
    `SELECT t.pid, t.platform, t.token FROM push_tokens t JOIN devices d ON d.pid = t.pid
     WHERE d.profile = ?1 AND t.${wanted} = 1
       AND NOT EXISTS (SELECT 1 FROM bans b JOIN devices m ON m.pid = b.pid WHERE m.profile = ?1)
     ORDER BY t.updated DESC LIMIT ${MAX_PHONES}`,
  )
    .bind(to)
    .all<Phone>();
  if (phones.results.length === 0) return;
  const turn = await env.DB.prepare(
    `INSERT INTO pushes (profile, sender, kind, sent) SELECT ?1, ?2, ?3, ?4
     WHERE (SELECT count(*) FROM pushes WHERE sender = ?2 AND sent > ?6) < ${MAX_AN_HOUR}
     ON CONFLICT (profile, sender, kind) DO UPDATE SET sent = excluded.sent WHERE sent <= ?5`,
  )
    .bind(to, from, kind, now, now - AGAIN_MS[kind], now - 60 * MINUTE_MS)
    .run();
  if (turn.meta.changes === 0) return;

  const [title, body] = WORDS[kind](sender.name);
  const message: Message = { kind, from, name: sender.name, title, body, until };
  await Promise.all(
    phones.results.map(async (phone) => {
      try {
        const send = phone.platform === "fcm" ? google : apple;
        if (send && (await send(phone, message, fetchImpl)) === "gone") {
          // Unless the phone saved a newer one meanwhile.
          await env.DB.prepare("DELETE FROM push_tokens WHERE pid = ? AND token = ?").bind(phone.pid, phone.token).run();
        }
      } catch (error) {
        errorLog.add(from, "push error", error);
      }
    }),
  );
}

type Send = (phone: Phone, message: Message, fetchImpl: Fetch) => Promise<"sent" | "gone">;

// MARK: - Apple

function appleSender(env: Env): Send | null {
  const { APNS_KEY: key, APNS_KEY_ID: keyId } = env;
  if (!key || !keyId) return null;
  const dot = env.APP_ID.indexOf(".");
  const [team, topic] = [env.APP_ID.slice(0, dot), env.APP_ID.slice(dot + 1)];
  return async (phone, message, fetchImpl) => {
    const host = phone.platform === "apns-sandbox" ? "api.sandbox.push.apple.com" : "api.push.apple.com";
    const response = await fetchImpl(`https://${host}/3/device/${phone.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${await applePass(env, key, keyId, team)}`,
        "apns-topic": topic,
        "apns-push-type": "alert",
        // A game won't wait; a friend request may until the phone wakes.
        "apns-priority": message.kind === "invite" ? "10" : "5",
        "apns-expiration": String(Math.floor(message.until / 1000)),
        // A newer one from the same player takes its place.
        "apns-collapse-id": `${message.kind}-${message.from}`,
      },
      body: JSON.stringify({
        aps: { alert: { title: message.title, body: message.body }, sound: "default", "thread-id": message.kind === "invite" ? "invites" : "friends" },
        kind: message.kind,
        from: message.from,
        name: message.name,
      }),
    });
    if (response.ok) return "sent";
    const { reason } = (await response.json().catch(() => ({}))) as { reason?: string };
    if (response.status === 410 || reason === "BadDeviceToken" || reason === "DeviceTokenNotForTopic") return "gone";
    throw new Error(`apns ${response.status} ${reason ?? ""}`);
  };
}

/** Signs us in to Apple. */
async function applePass(env: Env, pem: string, keyId: string, team: string): Promise<string> {
  const now = Date.now();
  const kept = await env.DB.prepare("SELECT pass FROM push_passes WHERE key_id = ? AND made > ?").bind(keyId, now - PASS_MS).first<string>("pass");
  if (kept) return kept;
  const body = jwtBody({ alg: "ES256", kid: keyId }, { iss: team, iat: Math.floor(now / 1000) });
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(pem), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, utf8(body));
  // Two at the same moment: the first one's is used by both.
  await env.DB.prepare("INSERT INTO push_passes (key_id, pass, made) VALUES (?1, ?2, ?3) ON CONFLICT (key_id) DO UPDATE SET pass = excluded.pass, made = excluded.made WHERE made <= ?4")
    .bind(keyId, `${body}.${toBase64Url(new Uint8Array(signature))}`, now, now - PASS_MS)
    .run();
  return (await env.DB.prepare("SELECT pass FROM push_passes WHERE key_id = ?").bind(keyId).first<string>("pass"))!;
}

// MARK: - Google

/** Kept between requests for its access token. */
let google: { key: string; project: string; access: GoogleAccess } | undefined;

function googleSender(env: Env, fetchImpl: Fetch): Send | null {
  const key = env.FCM_SERVICE_ACCOUNT;
  if (!key) return null;
  if (google?.key !== key) {
    const account = JSON.parse(key) as ServiceAccount;
    google = { key, project: account.project_id ?? "", access: new GoogleAccess(account, "https://www.googleapis.com/auth/firebase.messaging", fetchImpl) };
  }
  const { project, access } = google;
  return async (phone, message, fetchImpl) => {
    const response = await fetchImpl(`https://fcm.googleapis.com/v1/projects/${project}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${await access.token()}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: phone.token,
          notification: { title: message.title, body: message.body },
          // `from` is a word Google keeps for itself.
          data: { kind: message.kind, player: message.from, name: message.name },
          android: {
            priority: message.kind === "invite" ? "HIGH" : "NORMAL",
            ttl: `${Math.max(0, Math.floor((message.until - Date.now()) / 1000))}s`,
            // A newer one from the same player takes its place.
            notification: { channel_id: message.kind === "invite" ? "invites" : "friends", tag: `${message.kind}-${message.from}` },
          },
        },
      }),
    });
    if (response.ok) return "sent";
    const answer = await response.text();
    if (response.status === 404 && answer.includes("UNREGISTERED")) return "gone";
    if (response.status === 403 && answer.includes("SENDER_ID_MISMATCH")) return "gone";
    throw new Error(`fcm ${response.status}`);
  };
}
