// One Durable Object per room code. The captain (host) and up to three guests each hold a
// WebSocket to it; it passes Stay Low's NetMsg lines between them unchanged and stores
// nothing. Hibernatable sockets: an empty or quiet room costs nothing.
//
// Wire protocol (text frames; see README.md):
//   guest → relay   "<NetMsg JSON>"                    forwarded to the host as "<peer> <NetMsg JSON>"
//   host  → relay   "<peer> <NetMsg JSON>"             to one guest, which gets "<NetMsg JSON>"
//   host  → relay   "* <NetMsg JSON>"                  to every guest
//   relay → client  "!{...}"                           relay events: hosting, welcome, join, left, hostLeft, error
//   client → relay  "!{\"t\":\"close\"}"               host only: close the room now

import { DurableObject } from "cloudflare:workers";
import { randomBytes, toBase64Url } from "./bytes";
import type { Env } from "./env";

export const MAX_GUESTS = 3;
export const MAX_FRAME = 8 * 1024;

/** Close codes the app reads (4000–4999 are free for applications). */
export const CLOSE = {
  hostLeft: 4001,
  replaced: 4002,
  notFound: 4004,
  taken: 4009,
  full: 4029,
  tooBig: 4013,
} as const;

interface Attachment {
  role: "host" | "guest";
  pid: string;
  /** Guests: the short id the host addresses them by. */
  peer?: string;
  /** A host replaced by a newer connection of the same player: its close is quiet. */
  replaced?: boolean;
}

export class Room extends DurableObject<Env> {
  async fetch(request: Request): Promise<Response> {
    const role = request.headers.get("X-Relay-Role");
    const pid = request.headers.get("X-Relay-Player");
    const code = request.headers.get("X-Relay-Code") ?? "";
    if ((role !== "host" && role !== "guest") || !pid) return new Response("bad request", { status: 400 });

    const pair = new WebSocketPair();
    const [client, server] = [pair[0], pair[1]];
    this.ctx.acceptWebSocket(server, [role]);

    if (role === "host") {
      this.acceptHost(server, pid, code);
    } else {
      this.acceptGuest(server, pid);
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  private acceptHost(ws: WebSocket, pid: string, code: string) {
    const others = this.ctx.getWebSockets("host").filter((other) => other !== ws);
    if (others.some((other) => attachment(other)?.pid !== pid)) {
      // Someone else is captain with this code: the app picks another.
      ws.serializeAttachment({ role: "host", pid, replaced: true } satisfies Attachment);
      reject(ws, "taken", CLOSE.taken);
      return;
    }
    // The same player again (reopened their own link, or a dropped connection): a fresh room.
    for (const old of others) {
      old.serializeAttachment({ ...attachment(old)!, replaced: true });
      safeClose(old, CLOSE.replaced, "replaced");
    }
    this.closeGuests();
    ws.serializeAttachment({ role: "host", pid } satisfies Attachment);
    event(ws, { t: "hosting", code });
  }

  private acceptGuest(ws: WebSocket, pid: string) {
    const host = this.host();
    if (!host) {
      ws.serializeAttachment({ role: "guest", pid } satisfies Attachment);
      reject(ws, "notFound", CLOSE.notFound);
      return;
    }
    const guests = this.guests().filter((other) => other !== ws);
    if (guests.length >= MAX_GUESTS) {
      ws.serializeAttachment({ role: "guest", pid } satisfies Attachment);
      reject(ws, "full", CLOSE.full);
      return;
    }
    const taken = new Set(guests.map((guest) => attachment(guest)?.peer));
    let peer: string;
    do {
      peer = "g" + toBase64Url(randomBytes(3));
    } while (taken.has(peer));
    ws.serializeAttachment({ role: "guest", pid, peer } satisfies Attachment);
    event(ws, { t: "welcome", peer });
    event(host, { t: "join", peer });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer) {
    if (typeof message !== "string") return;
    if (message.length > MAX_FRAME) {
      safeClose(ws, CLOSE.tooBig, "frame too big");
      return;
    }
    const me = attachment(ws);
    if (!me || me.replaced) return;

    if (message.startsWith("!")) {
      // Relay commands. Only the host's close for now.
      if (me.role === "host" && message.includes('"close"')) {
        this.closeGuests();
        safeClose(ws, 1000, "closed");
      }
      return;
    }

    if (me.role === "guest") {
      const host = this.host();
      if (host) safeSend(host, `${me.peer} ${message}`);
      return;
    }

    const space = message.indexOf(" ");
    if (space <= 0) return;
    const target = message.slice(0, space);
    const body = message.slice(space + 1);
    for (const guest of this.guests()) {
      if (target === "*" || attachment(guest)?.peer === target) safeSend(guest, body);
    }
  }

  async webSocketClose(ws: WebSocket, code: number, reason: string) {
    this.gone(ws);
    safeClose(ws, code === 1005 || code === 1006 ? 1000 : code, reason);
  }

  async webSocketError(ws: WebSocket) {
    this.gone(ws);
  }

  private gone(ws: WebSocket) {
    const me = attachment(ws);
    if (!me || me.replaced) return;
    if (me.role === "host") {
      // The captain left: the team is over.
      this.closeGuests();
    } else if (me.peer) {
      const host = this.host();
      if (host) event(host, { t: "left", peer: me.peer });
    }
  }

  private host(): WebSocket | undefined {
    return this.ctx.getWebSockets("host").find((ws) => {
      const a = attachment(ws);
      return a && !a.replaced && ws.readyState === WebSocket.OPEN;
    });
  }

  private guests(): WebSocket[] {
    return this.ctx.getWebSockets("guest").filter((ws) => attachment(ws)?.peer && ws.readyState === WebSocket.OPEN);
  }

  private closeGuests() {
    for (const guest of this.guests()) {
      guest.serializeAttachment({ ...attachment(guest)!, peer: undefined });
      event(guest, { t: "hostLeft" });
      safeClose(guest, CLOSE.hostLeft, "host left");
    }
  }
}

function attachment(ws: WebSocket): Attachment | undefined {
  return (ws.deserializeAttachment() as Attachment | null) ?? undefined;
}

function event(ws: WebSocket, body: Record<string, unknown>) {
  safeSend(ws, "!" + JSON.stringify(body));
}

function reject(ws: WebSocket, error: string, code: number) {
  event(ws, { t: "error", error });
  safeClose(ws, code, error);
}

function safeSend(ws: WebSocket, text: string) {
  try {
    ws.send(text);
  } catch {
    // Closing already.
  }
}

function safeClose(ws: WebSocket, code: number, reason: string) {
  try {
    ws.close(code, reason);
  } catch {
    // Closed already.
  }
}
