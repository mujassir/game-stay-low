// One Durable Object per room code. The captain (host) and up to three guests each hold a
// WebSocket to it; it passes Stay Low's NetMsg lines between them unchanged and stores
// nothing. Hibernatable sockets: an empty or quiet room costs nothing.
//
// Wire protocol (text frames; see README.md):
//   guest → relay   "<NetMsg JSON>"                    forwarded to the host as "<peer> <NetMsg JSON>"
//   host  → relay   "<peer> <NetMsg JSON>"             to one guest, which gets "<NetMsg JSON>"
//   host  → relay   "* <NetMsg JSON>"                  to every guest
//   relay → client  "!{...}"                           relay events: hosting, welcome, join, left, players, hostLeft, voice, error
//   client → relay  "!{\"t\":\"close\"}"               host only: close the room now
//   client → relay  "!{\"t\":\"kick\",\"peer\":…}"     host only: that guest is out

import { errorLog } from "./errorLog";
import { DurableObject } from "cloudflare:workers";
import { randomBytes, toBase64Url } from "./bytes";
import type { Env } from "./env";
import { recordPlayed, roomPlayer } from "./safety";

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
  notAllowed: 4003,
} as const;

/** Someone talking in the room's voice chat (#63): their SFU session's "mic" track. */
export interface VoicePeer {
  /** The player's id in the game (MatchPlayer.id), for the app to show who's talking. */
  member: string;
  session: string;
}

interface VoiceEntry extends VoicePeer {
  pid: string;
}

interface Attachment {
  role: "host" | "guest";
  pid: string;
  /** Their public player ID (#71). */
  profile?: string;
  /** Their id in the game (MatchPlayer.id), as the app said when it connected. */
  member?: string;
  /** Guests: the short id the host addresses them by. */
  peer?: string;
  /** This app takes other players' balls straight from the relay (`copies=1`). */
  copies?: boolean;
  /** A host replaced by a newer connection of the same player: its close is quiet. */
  replaced?: boolean;
}

export class Room extends DurableObject<Env> {
  async fetch(request: Request): Promise<Response> {
    const role = request.headers.get("X-Relay-Role");
    const pid = request.headers.get("X-Relay-Player");
    const code = request.headers.get("X-Relay-Code") ?? "";
    if ((role !== "host" && role !== "guest") || !pid) return new Response("bad request", { status: 400 });

    // Before anything changes here: from the checks to the welcome nothing else runs.
    const player = await roomPlayer(this.env, pid);
    const who = { pid, profile: player.profile ?? undefined, member: request.headers.get("X-Relay-Member") || undefined, copies: request.headers.get("X-Relay-Copies") === "1" || undefined };

    const pair = new WebSocketPair();
    const [client, server] = [pair[0], pair[1]];
    this.ctx.acceptWebSocket(server, [role]);

    const refusal = player.banned ? "suspended" : player.profile === null ? "noProfile" : null;
    if (refusal) {
      server.serializeAttachment({ role, ...who, replaced: true } satisfies Attachment);
      reject(server, refusal, CLOSE.notAllowed);
    } else if (role === "host") {
      this.acceptHost(server, who, code);
    } else {
      this.acceptGuest(server, who, player.blocks);
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  private acceptHost(ws: WebSocket, who: Who, code: string) {
    const { pid } = who;
    const others = this.ctx.getWebSockets("host").filter((other) => other !== ws);
    if (others.some((other) => attachment(other)?.pid !== pid)) {
      // Someone else is captain with this code: the app picks another.
      ws.serializeAttachment({ role: "host", ...who, replaced: true } satisfies Attachment);
      reject(ws, "taken", CLOSE.taken);
      return;
    }
    // The same player again (reopened their own link, or a dropped connection): a fresh room.
    for (const old of others) {
      old.serializeAttachment({ ...attachment(old)!, replaced: true });
      safeClose(old, CLOSE.replaced, "replaced");
    }
    this.closeGuests();
    this.setVoice([]);
    ws.serializeAttachment({ role: "host", ...who } satisfies Attachment);
    event(ws, { t: "hosting", code });
  }

  private acceptGuest(ws: WebSocket, who: Who, blocks: Set<string>) {
    const { pid } = who;
    const host = this.host();
    if (!host) {
      ws.serializeAttachment({ role: "guest", ...who } satisfies Attachment);
      reject(ws, "notFound", CLOSE.notFound);
      return;
    }
    const guests = this.guests().filter((other) => other !== ws);
    if (guests.length >= MAX_GUESTS) {
      ws.serializeAttachment({ role: "guest", ...who } satisfies Attachment);
      reject(ws, "full", CLOSE.full);
      return;
    }
    if ([host, ...guests].some((other) => blocks.has(attachment(other)?.profile ?? ""))) {
      // One of them blocked the other. The app only says it couldn't join.
      ws.serializeAttachment({ role: "guest", ...who } satisfies Attachment);
      reject(ws, "unavailable", CLOSE.notAllowed);
      return;
    }
    const taken = new Set(guests.map((guest) => attachment(guest)?.peer));
    let peer: string;
    do {
      peer = "g" + toBase64Url(randomBytes(3));
    } while (taken.has(peer));
    ws.serializeAttachment({ role: "guest", ...who, peer } satisfies Attachment);
    event(ws, { t: "welcome", peer });
    // With `copies` the captain leaves this guest's share of the others' balls to us.
    event(host, attachment(host)!.copies && who.copies ? { t: "join", peer, copies: true } : { t: "join", peer });
    this.announcePlayers();
    const voice = this.voice();
    if (voice.length > 0) event(ws, { t: "voice", peers: voice.map(({ member, session }) => ({ member, session })) });
    const others = [host, ...guests].map((other) => attachment(other)!.pid);
    // Only for the Recently Played list: the room never waits for it or fails with it.
    this.ctx.waitUntil(
      recordPlayed(this.env, pid, others).catch((error) => errorLog.add(pid, "recent not saved", error)),
    );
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
      // Relay commands, from the host only.
      if (me.role !== "host") return;
      const command = parse(message.slice(1));
      if (command?.t === "close") {
        this.closeGuests();
        safeClose(ws, 1000, "closed");
      } else if (command?.t === "kick") {
        const guest = this.guests().find((other) => attachment(other)?.peer === command.peer);
        if (guest) {
          const { pid } = attachment(guest)!;
          this.letGo(guest);
          if (!this.members().has(pid)) this.removeVoice(pid);
        }
      }
      return;
    }

    if (me.role === "guest") {
      const host = this.host();
      if (!host) return;
      safeSend(host, `${me.peer} ${message}`);
      if (attachment(host)!.copies && isBallOf(me.member, message)) {
        for (const guest of this.guests()) if (guest !== ws && attachment(guest)?.copies) safeSend(guest, message);
      }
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
    if (!this.members(ws).has(me.pid)) this.removeVoice(me.pid);
    if (me.role === "host") {
      // The captain left: the team is over.
      this.closeGuests();
      this.setVoice([]);
    } else if (me.peer) {
      const host = this.host();
      if (host) event(host, { t: "left", peer: me.peer });
    }
  }

  // MARK: Voice (#63). The Worker makes the SFU calls; the room says who may.

  /** In the room now: the captain, or a guest who got in. */
  voiceMember(pid: string): boolean {
    return this.members().has(pid);
  }

  /** Published a microphone: everyone learns the new session. False if no longer in the room. */
  voicePublished(pid: string, member: string, session: string): boolean {
    if (!this.members().has(pid)) return false;
    const voice = this.voice().filter((entry) => entry.pid !== pid && entry.member !== member);
    voice.push({ pid, member, session });
    this.setVoice(voice);
    this.announceVoice();
    return true;
  }

  /** `session` must be this player's; returns which of `publishers` they may hear. */
  voiceCheck(pid: string, session: string, publishers: string[]): { ok: boolean; publishers: string[] } {
    const voice = this.voice();
    if (!this.members().has(pid) || !voice.some((entry) => entry.pid === pid && entry.session === session)) {
      return { ok: false, publishers: [] };
    }
    const allowed = new Set(voice.filter((entry) => entry.pid !== pid).map((entry) => entry.session));
    return { ok: true, publishers: [...new Set(publishers)].filter((publisher) => allowed.has(publisher)) };
  }

  /** Left voice (or the room). */
  voiceLeave(pid: string): void {
    this.removeVoice(pid);
  }

  private voice(): VoiceEntry[] {
    return (this.ctx.storage.kv.get("voice") as VoiceEntry[] | undefined) ?? [];
  }

  private setVoice(voice: VoiceEntry[]) {
    this.ctx.storage.kv.put("voice", voice);
  }

  private removeVoice(pid: string) {
    const voice = this.voice();
    const kept = voice.filter((entry) => entry.pid !== pid);
    if (kept.length === voice.length) return;
    this.setVoice(kept);
    this.announceVoice();
  }

  private announceVoice() {
    const peers = this.voice().map(({ member, session }) => ({ member, session }));
    const host = this.host();
    for (const ws of host ? [host, ...this.guests()] : []) event(ws, { t: "voice", peers });
  }

  /** Players with a live socket, `except` one closing now. */
  private members(except?: WebSocket): Set<string> {
    const host = this.host();
    const live = host ? [host, ...this.guests()] : [];
    return new Set(live.filter((ws) => ws !== except).map((ws) => attachment(ws)!.pid));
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
    for (const guest of this.guests()) this.letGo(guest);
  }

  private letGo(guest: WebSocket) {
    guest.serializeAttachment({ ...attachment(guest)!, peer: undefined });
    event(guest, { t: "hostLeft" });
    safeClose(guest, CLOSE.hostLeft, "host left");
  }

  /** Everyone's public player ID by their id in the game, to report or block from the lobby. */
  private announcePlayers() {
    const host = this.host();
    const live = host ? [host, ...this.guests()] : [];
    const players = live.flatMap((ws) => {
      const { member, profile } = attachment(ws)!;
      return member && profile ? [{ member, id: profile }] : [];
    });
    if (players.length > 0) for (const ws of live) event(ws, { t: "players", players });
  }
}

type Who = Pick<Attachment, "pid" | "profile" | "member" | "copies">;

function parse(text: string): { t?: unknown; peer?: unknown } | null {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

/** A `NetMsg` ball that its sender says is their own: nobody moves another player's ball. */
function isBallOf(member: string | undefined, line: string): boolean {
  if (!member || !line.startsWith('{"ball":')) return false;
  return (parse(line) as { ball?: { from?: unknown } } | null)?.ball?.from === member;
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
