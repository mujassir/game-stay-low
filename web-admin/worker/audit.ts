import type { Env } from "./env";

/** Kept for a year (index.ts, `scheduled`). */
export async function audit(env: Env, admin: string, action: string, target: string | null, details?: Record<string, unknown>): Promise<void> {
  await env.ADMIN.prepare("INSERT INTO audit (at, admin, action, target, details) VALUES (?, ?, ?, ?, ?)")
    .bind(Date.now(), admin, action, target, details ? JSON.stringify(details) : null)
    .run();
}

const PAGE = 50;

/** Newest first; `before` is the last id of the page before. */
export async function listAudit(env: Env, before: number | null, target: string | null) {
  const rows = await env.ADMIN.prepare("SELECT * FROM audit WHERE id < ?1 AND (?2 IS NULL OR target = ?2) ORDER BY id DESC LIMIT ?3")
    .bind(before ?? Number.MAX_SAFE_INTEGER, target, PAGE + 1)
    .all<{ id: number; at: number; admin: string; action: string; target: string | null; details: string | null }>();
  return {
    entries: rows.results.slice(0, PAGE).map((row) => ({ ...row, details: row.details ? (JSON.parse(row.details) as Record<string, unknown>) : null })),
    more: rows.results.length > PAGE,
  };
}
