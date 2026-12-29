// Signing in with a code sent by email, and the admin sessions it starts. No passwords.

import { randomBytes, sha256, toBase64Url, utf8 } from "../../Server/relay/src/bytes";
import { BadRequest, json, readJson, string } from "../../Server/relay/src/http";
import { audit } from "./audit";
import { DAY_MS, type Env } from "./env";
import type { Role } from "./roles";

export const CODE_MS = 10 * 60 * 1000;
export const MAX_ATTEMPTS = 5;
export const MAX_CODES_AN_HOUR = 6;
/** A session ends this long after its last use, and in any case after SESSION_MS. */
const IDLE_MS = DAY_MS;
const SESSION_MS = 7 * DAY_MS;
const COOKIE = "__Secure-staylow_admin";
/** `attempts` of a code that was used. */
const USED = 1000;

export interface Admin {
  email: string;
  role: Role;
  session: string;
}

const hash = async (text: string) => toBase64Url(await sha256(utf8(text)));

export const cleanEmail = (text: string) => text.trim().toLowerCase();
export const isEmail = (text: string) => text.length <= 254 && /^[^\s@<>",;]+@[^\s@<>",;]+\.[^\s@<>",;]+$/.test(text);

/** Six digits, each as likely as the next. */
function makeCode(): string {
  for (;;) {
    const n = crypto.getRandomValues(new Uint32Array(1))[0];
    // Past the last whole million: would favour the low codes.
    if (n < 4_294_000_000) return String(n % 1_000_000).padStart(6, "0");
  }
}

/**
 * POST login {email} → {request}. The answer is the same, and as quick, for an email that isn't
 * an admin's: nobody learns from it who is.
 */
export async function login(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
  const email = cleanEmail(string(await readJson(request), "email", 254));
  if (!isEmail(email)) throw new BadRequest("That isn't an email address.");
  if (!(await allowed(request, env))) return json({ error: "Too many tries. Wait a minute." }, {}, 429);
  const id = toBase64Url(randomBytes(24));
  ctx.waitUntil(sendCode(env, email, id).catch((error: unknown) => console.error("login code not sent", error instanceof Error ? error.message : "unknown")));
  return json({ request: id });
}

async function sendCode(env: Env, email: string, id: string): Promise<void> {
  const code = makeCode();
  const now = Date.now();
  const saved = await env.ADMIN.prepare(
    `INSERT INTO login_codes (id_hash, email, code_hash, created) SELECT ?1, ?2, ?3, ?4
     WHERE EXISTS (SELECT 1 FROM admins WHERE email = ?2)
       AND (SELECT count(*) FROM login_codes WHERE email = ?2 AND created > ?5) < ${MAX_CODES_AN_HOUR}`,
  )
    .bind(await hash(id), email, await hash(`${id}:${code}`), now, now - 3600_000)
    .run();
  if (saved.meta.changes === 0) return;
  await env.EMAIL.send({
    from: { email: env.MAIL_FROM, name: "Stay Low Admin" },
    to: email,
    subject: `${code} is your Stay Low admin code`,
    text: `Your code for the Stay Low admin portal is ${code}.\n\nIt works once, for 10 minutes, in the browser that asked for it. If you didn't ask for it, ignore this email and don't give the code to anyone.\n`,
  });
}

/** POST verify {request, code}: starts a session. */
export async function verify(request: Request, env: Env): Promise<Response> {
  const body = await readJson(request);
  const id = string(body, "request", 64);
  const code = string(body, "code", 20).replace(/\s/g, "");
  if (!(await allowed(request, env))) return json({ error: "Too many tries. Wait a minute." }, {}, 429);
  const wrong = () => json({ error: "That code is wrong or too old." }, {}, 401);
  const now = Date.now();
  const idHash = await hash(id);
  // Counted before it's checked, so tries at the same moment count too.
  const row = await env.ADMIN.prepare("UPDATE login_codes SET attempts = attempts + 1 WHERE id_hash = ? AND attempts < ? AND created > ? RETURNING code_hash")
    .bind(idHash, MAX_ATTEMPTS, now - CODE_MS)
    .first<{ code_hash: string }>();
  if (!row || row.code_hash !== (await hash(`${id}:${code}`))) return wrong();
  // Used up, but the row still counts towards the hour's limit. Only one of two at once can do this.
  const used = await env.ADMIN.prepare(`UPDATE login_codes SET attempts = ${USED} WHERE id_hash = ? AND attempts < ${USED} AND email IN (SELECT email FROM admins) RETURNING email`)
    .bind(idHash)
    .first<{ email: string }>();
  if (!used) return wrong();
  const token = toBase64Url(randomBytes(32));
  await env.ADMIN.prepare("INSERT INTO sessions (id, token_hash, email, browser, created, used) VALUES (?1, ?2, ?3, ?4, ?5, ?5)")
    .bind(toBase64Url(randomBytes(9)), await hash(token), used.email, (request.headers.get("User-Agent") ?? "").slice(0, 300), now)
    .run();
  await audit(env, used.email, "signed in", null);
  return json({}, { "Set-Cookie": cookie(token, SESSION_MS / 1000) });
}

const allowed = async (request: Request, env: Env) =>
  (await env.LOGIN_LIMIT.limit({ key: request.headers.get("CF-Connecting-IP") ?? "unknown" })).success;

const cookie = (value: string, seconds: number) => `${COOKIE}=${value}; Path=/admin; Max-Age=${seconds}; HttpOnly; Secure; SameSite=Strict`;

/** Whose session the request's cookie is. The role is read each time: a change counts at once. */
export async function signedIn(request: Request, env: Env): Promise<Admin | null> {
  const token = new RegExp(`(?:^|;\\s*)${COOKIE}=([A-Za-z0-9_-]{43})(?:;|$)`).exec(request.headers.get("Cookie") ?? "")?.[1];
  if (!token) return null;
  const now = Date.now();
  const row = await env.ADMIN.prepare(
    "SELECT s.id AS session, s.used, a.email, a.role FROM sessions s JOIN admins a ON a.email = s.email WHERE s.token_hash = ? AND s.used > ? AND s.created > ?",
  )
    .bind(await hash(token), now - IDLE_MS, now - SESSION_MS)
    .first<Admin & { used: number }>();
  if (!row) return null;
  if (now - row.used > 5 * 60_000) await env.ADMIN.prepare("UPDATE sessions SET used = ? WHERE id = ?").bind(now, row.session).run();
  return { email: row.email, role: row.role, session: row.session };
}

export async function logout(env: Env, me: Admin): Promise<Response> {
  await env.ADMIN.prepare("DELETE FROM sessions WHERE id = ?").bind(me.session).run();
  return json({}, { "Set-Cookie": cookie("", 0) });
}

export const forgetLogins = (env: Env, now: number) => [
  env.ADMIN.prepare("DELETE FROM login_codes WHERE created < ?").bind(now - 3600_000),
  env.ADMIN.prepare("DELETE FROM sessions WHERE used < ? OR created < ?").bind(now - IDLE_MS, now - SESSION_MS),
];

/** Sessions that still work. */
export async function listSessions(env: Env, me: Admin) {
  const now = Date.now();
  const rows = await env.ADMIN.prepare("SELECT id, email, browser, created, used FROM sessions WHERE used > ? AND created > ? ORDER BY used DESC")
    .bind(now - IDLE_MS, now - SESSION_MS)
    .all<{ id: string; email: string; browser: string; created: number; used: number }>();
  return { sessions: rows.results.map((row) => ({ ...row, current: row.id === me.session })) };
}
