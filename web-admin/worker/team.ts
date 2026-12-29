// The admins themselves. System admins only.

import { BadRequest, json, readJson, string } from "../../Server/relay/src/http";
import { audit } from "./audit";
import { cleanEmail, isEmail, type Admin } from "./auth";
import type { Env } from "./env";
import { isRole } from "./roles";

const problem = (error: string, status: number) => json({ error }, {}, status);
/** SQL: not the last system admin, so there is always someone who can manage admins. */
const NOT_LAST = "(role != 'system_admin' OR (SELECT count(*) FROM admins WHERE role = 'system_admin') > 1)";

export async function listTeam(env: Env) {
  const rows = await env.ADMIN.prepare("SELECT email, role, created, created_by FROM admins ORDER BY created").all();
  return { admins: rows.results };
}

export async function addAdmin(request: Request, env: Env, me: Admin): Promise<Response> {
  const body = await readJson(request);
  const email = cleanEmail(string(body, "email", 254));
  if (!isEmail(email)) throw new BadRequest("That isn't an email address.");
  if (!isRole(body.role)) throw new BadRequest("bad role");
  const added = await env.ADMIN.prepare("INSERT INTO admins (email, role, created, created_by) VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING")
    .bind(email, body.role, Date.now(), me.email)
    .run();
  if (added.meta.changes === 0) return problem("They are an admin already.", 409);
  await audit(env, me.email, "added admin", email, { role: body.role });
  return json({});
}

export async function changeAdmin(request: Request, env: Env, me: Admin, email: string): Promise<Response> {
  const { role } = await readJson(request);
  if (!isRole(role)) throw new BadRequest("bad role");
  if (email === me.email) return problem("Someone else has to change your role.", 409);
  const changed = await env.ADMIN.prepare(`UPDATE admins SET role = ?1 WHERE email = ?2 AND (?1 = 'system_admin' OR ${NOT_LAST})`).bind(role, email).run();
  if (changed.meta.changes === 0) return problem("No such admin.", 404);
  await audit(env, me.email, "changed role", email, { role });
  return json({});
}

export async function removeAdmin(env: Env, me: Admin, email: string): Promise<Response> {
  if (email === me.email) return problem("Someone else has to remove you.", 409);
  const removed = await env.ADMIN.prepare(`DELETE FROM admins WHERE email = ? AND ${NOT_LAST}`).bind(email).run();
  if (removed.meta.changes === 0) return problem("No such admin.", 404);
  await env.ADMIN.batch([
    env.ADMIN.prepare("DELETE FROM sessions WHERE email = ?").bind(email),
    env.ADMIN.prepare("DELETE FROM login_codes WHERE email = ?").bind(email),
  ]);
  await audit(env, me.email, "removed admin", email);
  return json({});
}

export async function endSession(env: Env, me: Admin, id: string): Promise<Response> {
  const ended = await env.ADMIN.prepare("DELETE FROM sessions WHERE id = ? RETURNING email").bind(id).first<{ email: string }>();
  if (!ended) return problem("That session has ended already.", 404);
  await audit(env, me.email, "ended session", ended.email);
  return json({});
}
