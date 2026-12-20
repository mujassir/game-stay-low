// Quick Match (#64): one Durable Object per queue, named "<mode>:v<protocol>", so only
// players of the same game mode and app protocol meet. Waiting players hold a WebSocket;
// when a group is ready each gets the room code to use and their role, and the queue
// closes their socket. Hibernatable: an empty queue costs nothing.
//
//   relay → client  !{"t":"waiting","count":n}                      players in this queue
//   relay → client  !{"t":"matched","code":"UYU234","role":"host"|"guest","size":n}
//   relay → client  !{"t":"timeout"}                                no one came in time

import { DurableObject } from "cloudflare:workers";
import { randomBytes } from "./bytes";
import type { Env } from "./env";

/** Game modes the app can queue for, and how many play together. */
export const QUICK_MODES: Record<string, { min: number; max: number }> = {
  survive: { min: 2, max: 4 },
  suddenDeath: { min: 2, max: 4 },
  lowGround: { min: 2, max: 4 },
  sprint60: { min: 2, max: 4 },
  sprint120: { min: 2, max: 4 },
  rings100: { min: 2, max: 4 },
  bars100: { min: 2, max: 4 },
  score10k: { min: 2, max: 4 },
  tagDuo: { min: 2, max: 2 },
  tagTeam: { min: 4, max: 4 },
};

/** Wait this long for a full group before starting with fewer. */
export const FILL_WAIT_MS = 8_000;
/** Then give up: no one is online for this mode. */
export const GIVE_UP_MS = 45_000;

export const MATCH_CLOSE = { matched: 1000, timeout: 4008, replaced: 4002 } as const;

interface Waiting {
  pid: string;
  since: number;
  done?: boolean;
}

export class Matchmaker extends DurableObject<Env> {
  async fetch(request: Request): Promise<Response> {
    const pid = request.headers.get("X-Relay-Player");
    const mode = request.headers.get("X-Relay-Mode") ?? "";
    const size = QUICK_MODES[mode];
    if (!pid || !size) return new Response("bad request", { status: 400 });
    this.ctx.storage.kv.put("mode", mode);

    const pair = new WebSocketPair();
    const [client, server] = [pair[0], pair[1]];
    // The same player again (a second search): only the newest counts.
    for (const old of this.waiting()) {
      if (attachment(old)?.pid === pid) {
        old.serializeAttachment({ ...attachment(old)!, done: true });
        safeClose(old, MATCH_CLOSE.replaced, "replaced");
      }
    }
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ pid, since: Date.now() } satisfies Waiting);
    await this.group(Date.now());
    return new Response(null, { status: 101, webSocket: client });
  }

  async alarm() {
    await this.group(Date.now());
  }

  async webSocketMessage() {
    // Clients only wait; leaving is closing the socket.
  }

  async webSocketClose(ws: WebSocket) {
    if (!attachment(ws)?.done) {
      ws.serializeAttachment({ ...attachment(ws)!, done: true });
      await this.group(Date.now());
    }
  }

  async webSocketError(ws: WebSocket) {
    await this.webSocketClose(ws);
  }

  /** Make every group that's ready, time out the long waits, and say who's waiting. */
  async group(now: number) {
    const size = QUICK_MODES[(this.ctx.storage.kv.get("mode") as string) ?? ""] ?? { min: 2, max: 4 };
    let queue = this.waiting().sort((a, b) => attachment(a)!.since - attachment(b)!.since);

    for (const ws of queue) {
      if (now - attachment(ws)!.since >= GIVE_UP_MS) {
        ws.serializeAttachment({ ...attachment(ws)!, done: true });
        event(ws, { t: "timeout" });
        safeClose(ws, MATCH_CLOSE.timeout, "timeout");
      }
    }
    queue = queue.filter((ws) => !attachment(ws)!.done);

    // Full groups straight away; a smaller one once the oldest has waited long enough.
    while (queue.length >= size.max) this.match(queue.splice(0, size.max));
    if (queue.length >= size.min && now - attachment(queue[0])!.since >= FILL_WAIT_MS) {
      this.match(queue.splice(0, size.max));
    }

    for (const ws of queue) event(ws, { t: "waiting", count: queue.length });
    if (queue.length > 0) {
      const oldest = attachment(queue[0])!.since;
      const fill = queue.length >= size.min ? oldest + FILL_WAIT_MS : Infinity;
      await this.ctx.storage.setAlarm(Math.max(now + 50, Math.min(fill, oldest + GIVE_UP_MS)));
    } else {
      await this.ctx.storage.deleteAlarm();
    }
  }

  /** One group: a new room code; whoever waited longest is captain. */
  private match(group: WebSocket[]) {
    const code = roomCode();
    group.forEach((ws, index) => {
      ws.serializeAttachment({ ...attachment(ws)!, done: true });
      event(ws, { t: "matched", code, role: index === 0 ? "host" : "guest", size: group.length });
      safeClose(ws, MATCH_CLOSE.matched, "matched");
    });
  }

  private waiting(): WebSocket[] {
    return this.ctx.getWebSockets().filter((ws) => {
      const a = attachment(ws);
      return a && !a.done && ws.readyState === WebSocket.OPEN;
    });
  }
}

/** A room code like the app makes: 3 letters, 3 digits, no look-alikes. */
export function roomCode(): string {
  const letters = "ABCDEFGHJKMNPQRSTUVWXYZ";
  const digits = "23456789";
  const bytes = randomBytes(6);
  return [0, 1, 2].map((i) => letters[bytes[i] % letters.length]).join("") + [3, 4, 5].map((i) => digits[bytes[i] % digits.length]).join("");
}

function attachment(ws: WebSocket): Waiting | undefined {
  return (ws.deserializeAttachment() as Waiting | null) ?? undefined;
}

function event(ws: WebSocket, body: Record<string, unknown>) {
  try {
    ws.send("!" + JSON.stringify(body));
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
