// A player's live line for invites and friend requests: one Durable Object per profile, named
// by its public ID, holding a WebSocket for each phone with the app open. What waits for an
// answer goes down it the moment it changes; without the line the apps ask (GET /v1/invites).
// Hibernatable, and messages out are free, so a quiet line costs nothing.
//
//   relay → client  {"invites":[…],"requests":[…],"sent":[…],"asks":[…],"asked":[…]}     as GET /v1/invites, whenever it changes
//   client → relay  nothing (WebSocket pings only)

import { DurableObject, waitUntil } from "cloudflare:workers";
import type { Env } from "./env";
import { errorLog } from "./errorLog";
import { waiting } from "./invites";

export const INBOX_CLOSE = { replaced: 4002 } as const;
/** Phones on one profile at once. */
export const MAX_LINES = 8;

interface Line {
  pid: string;
  profile: string;
}

export class Inbox extends DurableObject<Env> {
  /** Lists go out in the order things happened. */
  private last: Promise<void> = Promise.resolve();

  async fetch(request: Request): Promise<Response> {
    const pid = request.headers.get("X-Relay-Player");
    const profile = request.headers.get("X-Relay-Profile");
    if (!pid || !profile) return new Response("bad request", { status: 400 });
    const lines = this.ctx.getWebSockets();
    // The same phone again: its old line is dead.
    const old = lines.filter((ws) => (ws.deserializeAttachment() as Line | null)?.pid === pid);
    const others = lines.filter((ws) => !old.includes(ws));
    for (const ws of [...old, ...others.slice(0, Math.max(0, others.length - MAX_LINES + 1))]) close(ws, INBOX_CLOSE.replaced, "replaced");
    const pair = new WebSocketPair();
    this.ctx.acceptWebSocket(pair[1]);
    pair[1].serializeAttachment({ pid, profile } satisfies Line);
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  /** Something changed for this player: tells their phones. */
  ring(): Promise<void> {
    this.last = this.last.catch(() => {}).then(() => this.tell());
    return this.last;
  }

  private async tell(): Promise<void> {
    const profile = this.ctx.getWebSockets().map((ws) => (ws.deserializeAttachment() as Line | null)?.profile).find(Boolean);
    if (!profile) return;
    const text = JSON.stringify(await waiting(this.env, profile));
    for (const ws of this.ctx.getWebSockets()) {
      try {
        ws.send(text);
      } catch {
        // Closing: the phone asks when it's back.
      }
    }
  }

  async webSocketMessage(): Promise<void> {}

  async webSocketClose(ws: WebSocket): Promise<void> {
    close(ws, 1000, "bye");
  }
}

function close(ws: WebSocket, code: number, reason: string): void {
  try {
    ws.close(code, reason);
  } catch {
    // Already closed.
  }
}

/** After the answer to whoever did it: they don't wait, and it can't fail for them. */
export function ring(env: Env, profile: string): void {
  waitUntil(
    env.INBOXES.get(env.INBOXES.idFromName(profile))
      .ring()
      .catch((error: unknown) => errorLog.add(profile, "inbox error", error)),
  );
}

/** GET /v1/inbox, a WebSocket. */
export async function openInbox(request: Request, env: Env, pid: string, profile: string): Promise<Response> {
  const headers = new Headers(request.headers);
  headers.delete("Authorization");
  headers.set("X-Relay-Player", pid);
  headers.set("X-Relay-Profile", profile);
  return env.INBOXES.get(env.INBOXES.idFromName(profile)).fetch(new Request(request, { headers }));
}
