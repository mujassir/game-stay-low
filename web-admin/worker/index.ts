// Stay Low admin portal: the API under /admin/api and the web app's files. See README.md.

import { BadRequest, json } from "../../Server/relay/src/http";
import { listAudit } from "./audit";
import { forgetLogins, listSessions, login, logout, signedIn, verify, type Admin } from "./auth";
import { DAY_MS, type Env } from "./env";
import {
  addNote,
  changeId,
  checkId,
  deletePlayer,
  editPlayer,
  forgetNotes,
  getPlayer,
  liftBan,
  listBans,
  listPlayers,
  recover,
  removeBlock,
  removeFriend,
  removeLink,
  removeNote,
  signOut,
  suggestIds,
  suspend,
  unlinkPhone,
  unsuspend,
} from "./players";
import { listReports, reviewReports } from "./reports";
import { may, NEEDS } from "./roles";
import { stats, system } from "./stats";
import { addAdmin, changeAdmin, endSession, listTeam, removeAdmin } from "./team";

const API = "/admin/api/";
const AUDIT_DAYS = 365;

const HEADERS: Record<string, string> = {
  "Content-Security-Policy": "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
  "X-Robots-Tag": "noindex, nofollow",
};

export default {
  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    const now = Date.now();
    await env.ADMIN.batch([...forgetLogins(env, now), env.ADMIN.prepare("DELETE FROM audit WHERE at < ?").bind(now - AUDIT_DAYS * DAY_MS)]);
    await forgetNotes(env);
  },

  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const isApi = url.pathname.startsWith(API);
    const answer = isApi ? await api(request, env, ctx, url) : await env.ASSETS.fetch(request);
    const response = new Response(answer.body, answer);
    for (const [name, value] of Object.entries(HEADERS)) response.headers.set(name, value);
    if (isApi) response.headers.set("Cache-Control", "no-store");
    return response;
  },
} satisfies ExportedHandler<Env>;

async function api(request: Request, env: Env, ctx: ExecutionContext, url: URL): Promise<Response> {
  try {
    // Changes only from our own pages: the cookie alone isn't enough.
    if (request.method !== "GET" && request.headers.get("Origin") !== url.origin) return json({ error: "wrong origin" }, {}, 403);
    const path = url.pathname.slice(API.length).split("/").map(decodeURIComponent);
    const call = `${request.method} ${path.join("/")}`;
    if (call === "POST login") return await login(request, env, ctx);
    if (call === "POST verify") return await verify(request, env);
    const me = await signedIn(request, env);
    if (!me) return json({ error: "Sign in again." }, {}, 401);
    const route = ROUTES.find(([method, pattern]) => method === request.method && matches(pattern, path));
    if (!route) return json({ error: "not found" }, {}, 404);
    const [, pattern, need, handle] = route;
    if (need && !may(me.role, need)) return json({ error: "Your role can't do that." }, {}, 403);
    const args = path.filter((_, i) => pattern.split("/")[i] === "*");
    const result = await handle({ request, env, me, url }, args[0], args[1]);
    return result instanceof Response ? result : json(result);
  } catch (error) {
    if (error instanceof BadRequest) return json({ error: error.message }, {}, 400);
    if (error instanceof URIError) return json({ error: "bad path" }, {}, 400);
    console.error("admin error", error instanceof Error ? error.message : "unknown");
    return json({ error: "Something went wrong. The Worker's logs say what." }, {}, 500);
  }
}

interface Call {
  request: Request;
  env: Env;
  me: Admin;
  url: URL;
}
type Handler = (call: Call, a: string, b: string) => Promise<Response | object> | object;
type Route = [method: string, pattern: string, need: keyof typeof NEEDS | null, handle: Handler];

function matches(pattern: string, path: string[]): boolean {
  const parts = pattern.split("/");
  return parts.length === path.length && parts.every((part, i) => (part === "*" ? path[i] !== "" : part === path[i]));
}

/** Every route says what it needs (roles.ts); null is any admin. */
const ROUTES: Route[] = [
  ["GET", "me", null, ({ me }) => ({ email: me.email, role: me.role })],
  ["POST", "logout", null, ({ env, me }) => logout(env, me)],
  ["GET", "stats", null, ({ env }) => stats(env)],
  ["GET", "system", null, ({ env }) => system(env)],

  ["GET", "players", null, ({ env, url }) => listPlayers(env, url.searchParams)],
  ["GET", "players/*", null, ({ env }, id) => getPlayer(env, id)],
  ["PATCH", "players/*", "moderate", ({ request, env, me }, id) => editPlayer(request, env, me, id)],
  ["DELETE", "players/*", "manage", ({ env, me }, id) => deletePlayer(env, me, id)],
  ["POST", "players/*/suspend", "moderate", ({ request, env, me }, id) => suspend(request, env, me, id)],
  ["POST", "players/*/unsuspend", "moderate", ({ env, me }, id) => unsuspend(env, me, id)],
  ["POST", "players/*/notes", "moderate", ({ request, env, me }, id) => addNote(request, env, me, id)],
  ["DELETE", "players/*/notes/*", "moderate", ({ env, me }, id, note) => removeNote(env, me, id, note)],
  ["POST", "players/*/id", "manage", ({ request, env, me }, id) => changeId(request, env, me, id)],
  ["POST", "players/*/signout", "manage", ({ env, me }, id) => signOut(env, me, id)],
  ["POST", "players/*/recover", "manage", ({ request, env, me }, id) => recover(request, env, me, id)],
  ["DELETE", "players/*/phones/*", "manage", ({ env, me }, id, pid) => unlinkPhone(env, me, id, pid)],
  ["DELETE", "players/*/friends/*", "manage", ({ env, me }, id, other) => removeFriend(env, me, id, other)],
  ["DELETE", "players/*/links/*", "manage", ({ env, me }, id, provider) => removeLink(env, me, id, provider)],
  ["DELETE", "players/*/blocks/*", "manage", ({ env, me }, id, other) => removeBlock(env, me, id, other)],

  ["GET", "ids/suggest", null, ({ env }) => suggestIds(env)],
  ["GET", "ids/check/*", null, ({ env }, id) => checkId(env, id)],
  ["GET", "reports", null, ({ env, url }) => listReports(env, url.searchParams.get("all") === "1")],
  ["POST", "reports/*/review", "moderate", ({ env, me }, id) => reviewReports(env, me, id)],
  ["GET", "bans", null, ({ env }) => listBans(env)],
  ["DELETE", "bans/*", "moderate", ({ env, me }, pid) => liftBan(env, me, pid)],

  ["GET", "team", "system", ({ env }) => listTeam(env)],
  ["POST", "team", "system", ({ request, env, me }) => addAdmin(request, env, me)],
  ["PATCH", "team/*", "system", ({ request, env, me }, email) => changeAdmin(request, env, me, email)],
  ["DELETE", "team/*", "system", ({ env, me }, email) => removeAdmin(env, me, email)],
  ["GET", "sessions", "system", ({ env, me }) => listSessions(env, me)],
  ["DELETE", "sessions/*", "system", ({ env, me }, id) => endSession(env, me, id)],
  ["GET", "audit", "system", ({ env, url }) => listAudit(env, Number(url.searchParams.get("before")) || null, url.searchParams.get("target") || null)],
];
