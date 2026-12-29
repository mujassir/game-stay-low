import type { Role } from "../worker/roles";

export class ApiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}

export async function api<T = unknown>(method: string, path: string, body?: unknown): Promise<T> {
  let response: Response;
  try {
    response = await fetch(`/admin/api/${path}`, { method, body: body === undefined ? undefined : JSON.stringify(body) });
  } catch {
    throw new ApiError("No connection. Try again.", 0);
  }
  const answer = (await response.json().catch(() => ({}))) as { error?: string };
  if (response.ok) return answer as T;
  if (response.status === 401 && path !== "verify") window.dispatchEvent(new Event("signed-out"));
  throw new ApiError(answer.error ?? `Error ${response.status}`, response.status);
}

export interface Me {
  email: string;
  role: Role;
}

/** Someone in a list; no name once they're deleted. */
export interface Person {
  id: string;
  name: string | null;
  avatar: string | null;
}

export interface Player extends Person {
  name: string;
  findable: boolean;
  created: number;
  suspended: boolean;
  golden: boolean;
  online: boolean;
  game: "open" | "playing" | "full" | null;
  phones: number;
  reports: number;
}

export interface Phone {
  pid: string;
  suspended: number | null;
  platform: string | null;
  invites: number | null;
  friends: number | null;
  strangers: number | null;
}

export interface Entry {
  id: number;
  at: number;
  admin: string;
  action: string;
  target: string | null;
  details: Record<string, unknown> | null;
}

export interface PlayerDetails extends Player {
  phoneList: Phone[];
  links: { provider: string; since: number }[];
  friends: (Person & { state: string; since: number })[];
  blocks: (Person & { since: number })[];
  recent: (Person & { played: number })[];
  reportList: (Person & { reason: string; reported_name: string; created: number })[];
  notes: { id: number; text: string; admin: string; created: number }[];
  history: Entry[];
}

/** "HAF648" → "HAF-648", as the game shows it. */
export const showId = (id: string) => (id.length === 6 ? `${id.slice(0, 3)}-${id.slice(3)}` : id.length === 8 ? `${id.slice(0, 4)}-${id.slice(4)}` : id);
export const date = (ms: number) => new Date(ms).toLocaleDateString(undefined, { day: "numeric", month: "short", year: "numeric" });
export const time = (ms: number) => new Date(ms).toLocaleString(undefined, { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
export const count = (n: number) => n.toLocaleString();
export const plural = (n: number, word: string) => `${count(n)} ${word}${n === 1 ? "" : "s"}`;
