import { applyD1Migrations } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeAll, describe, expect, it } from "vitest";
import type { Env } from "../src/env";
import { handleVoice, type VoiceAction } from "../src/index";
import { Sfu } from "../src/sfu";

const worker = () => (exports as unknown as { default: Fetcher }).default;
const base = "https://relay.test";
const relayEnv = env as unknown as Env & { TEST_MIGRATIONS: Parameters<typeof applyD1Migrations>[1] };
beforeAll(() => applyD1Migrations(relayEnv.DB, relayEnv.TEST_MIGRATIONS));

/** Rooms only take players with a profile. */
async function makeProfile(token: string): Promise<string> {
  const secret = (crypto.randomUUID() + crypto.randomUUID()).replaceAll("-", "").slice(0, 43);
  const response = await (exports as unknown as { default: Fetcher }).default.fetch(`${base}/v1/profile`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}` },
    body: JSON.stringify({ secret, name: "Player" }),
  });
  return ((await response.json()) as { id: string }).id;
}

async function devToken(): Promise<string> {
  const response = await worker().fetch(`${base}/v1/player/dev`, {
    method: "POST",
    body: JSON.stringify({ deviceId: crypto.randomUUID() }),
  });
  const { token } = (await response.json()) as { token: string };
  await makeProfile(token);
  return token;
}

class Client {
  readonly frames: string[] = [];
  constructor(readonly ws: WebSocket) {
    ws.accept();
    ws.addEventListener("message", (event) => {
      this.frames.push(String(event.data));
    });
  }
  /** The latest voice event, waiting up to a second for one after `count` seen. */
  async voice(count: number): Promise<{ member: string; session: string }[]> {
    const deadline = Date.now() + 1000;
    for (;;) {
      const events = this.frames.filter((f) => f.startsWith('!{"t":"voice"'));
      if (events.length > count) return JSON.parse(events[events.length - 1].slice(1)).peers;
      if (Date.now() > deadline) throw new Error(`no voice event; have ${JSON.stringify(this.frames)}`);
      await new Promise((r) => setTimeout(r, 20));
    }
  }
  voiceEvents(): number {
    return this.frames.filter((f) => f.startsWith('!{"t":"voice"')).length;
  }
}

async function open(code: string, role: "host" | "guest", token: string): Promise<Client> {
  const response = await worker().fetch(`${base}/v1/rooms/${code}?role=${role}`, {
    headers: { Upgrade: "websocket", Authorization: `Bearer ${token}` },
  });
  expect(response.status).toBe(101);
  const client = new Client(response.webSocket!);
  await new Promise((r) => setTimeout(r, 30));
  return client;
}

let counter = 0;
const newCode = () => "VCE" + "23456789"[Math.floor(counter / 8) % 8] + "23456789"[counter++ % 8] + "2";

/** A fake Realtime SFU: records calls, hands out sessions s1, s2… */
function fakeSfu() {
  const calls: { method: string; path: string; body: any }[] = [];
  let sessions = 0;
  const sfu = new Sfu("app", "secret", async (input, init) => {
    const path = input.replace("https://rtc.live.cloudflare.com/v1/apps/app", "");
    const body = init?.body ? JSON.parse(String(init.body)) : undefined;
    calls.push({ method: init?.method ?? "GET", path, body });
    expect((init?.headers as Record<string, string>).Authorization).toBe("Bearer secret");
    if (path === "/sessions/new") return Response.json({ sessionId: `s${++sessions}` });
    if (path.endsWith("/tracks/new") && body.sessionDescription) {
      return Response.json({ sessionDescription: { type: "answer", sdp: OPUS + "a=mid:0" }, tracks: [{ mid: body.tracks[0].mid, trackName: "mic" }] });
    }
    if (path.endsWith("/tracks/new")) {
      return Response.json({
        requiresImmediateRenegotiation: true,
        sessionDescription: { type: "offer", sdp: OPUS + "a=mid:1" },
        tracks: body.tracks.map((t: any, i: number) => ({ sessionId: t.sessionId, trackName: "mic", mid: String(i + 1) })),
      });
    }
    return Response.json({});
  });
  return { sfu, calls };
}

async function voice(code: string, action: VoiceAction, token: string, body: unknown, sfu: Sfu | null) {
  const request = new Request(`${base}/v1/rooms/${code}/voice/${action}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  });
  const response = await handleVoice(request, env as unknown as Env, code, action, sfu);
  return { status: response.status, body: (await response.json()) as any };
}

/** The SFU's own SDP, and what the app gets: quiet when silent. */
const OPUS = "m=audio 9 X 111\r\na=rtpmap:111 opus/48000/2\r\n";
const QUIET = OPUS + "a=fmtp:111 usedtx=1\r\n";

describe("voice", () => {
  it("lets room members publish and hear each other", async () => {
    const code = newCode();
    const [hostToken, guestToken] = [await devToken(), await devToken()];
    const host = await open(code, "host", hostToken);
    const guest = await open(code, "guest", guestToken);
    const { sfu, calls } = fakeSfu();

    const published = await voice(code, "publish", hostToken, { offer: "host-offer", mid: "0", member: "hostA" }, sfu);
    expect(published).toEqual({ status: 200, body: { session: "s1", answer: QUIET + "a=mid:0" } });
    expect(calls[1].body.tracks).toEqual([{ location: "local", mid: "0", trackName: "mic" }]);
    expect(await guest.voice(0)).toEqual([{ member: "hostA", session: "s1" }]);
    expect(await host.voice(0)).toEqual([{ member: "hostA", session: "s1" }]);

    expect((await voice(code, "publish", guestToken, { offer: "g", mid: "0", member: "guestB" }, sfu)).body.session).toBe("s2");
    expect(await host.voice(1)).toEqual([
      { member: "hostA", session: "s1" },
      { member: "guestB", session: "s2" },
    ]);

    // The guest hears the captain; asking for its own or a stranger's session is dropped.
    const sub = await voice(code, "subscribe", guestToken, { session: "s2", publishers: ["s1", "s2", "elsewhere"] }, sfu);
    expect(sub).toEqual({ status: 200, body: { offer: QUIET + "a=mid:1", tracks: [{ session: "s1", mid: "1" }] } });
    expect(calls.at(-1)!.body.tracks).toEqual([{ location: "remote", sessionId: "s1", trackName: "mic" }]);
    expect((await voice(code, "answer", guestToken, { session: "s2", answer: "guest-answer" }, sfu)).status).toBe(200);
    expect(calls.at(-1)).toEqual({ method: "PUT", path: "/sessions/s2/renegotiate", body: { sessionDescription: { type: "answer", sdp: "guest-answer" } } });

    // Not your session: the captain can't act on the guest's.
    expect((await voice(code, "subscribe", hostToken, { session: "s2", publishers: ["s1"] }, sfu)).status).toBe(403);
    expect((await voice(code, "answer", hostToken, { session: "s2", answer: "x" }, sfu)).status).toBe(403);

    // Leaving voice tells the others.
    expect((await voice(code, "leave", guestToken, {}, sfu)).status).toBe(200);
    expect(await host.voice(2)).toEqual([{ member: "hostA", session: "s1" }]);
  });

  it("keeps strangers out", async () => {
    const code = newCode();
    const hostToken = await devToken();
    await open(code, "host", hostToken);
    const { sfu, calls } = fakeSfu();
    const stranger = await devToken();
    expect((await voice(code, "publish", stranger, { offer: "o", mid: "0", member: "x" }, sfu)).status).toBe(403);
    expect(calls).toHaveLength(0);
    expect((await voice(code, "publish", "t1.bad.token", { offer: "o", mid: "0", member: "x" }, sfu)).status).toBe(401);
    expect((await voice(code, "publish", hostToken, { offer: "o", mid: "0", member: "x" }, null)).status).toBe(503);
  });

  it("drops a player's voice when they leave the room, and tells late joiners", async () => {
    const code = newCode();
    const [hostToken, guestToken, lateToken] = [await devToken(), await devToken(), await devToken()];
    const host = await open(code, "host", hostToken);
    const guest = await open(code, "guest", guestToken);
    const { sfu } = fakeSfu();
    await voice(code, "publish", guestToken, { offer: "o", mid: "0", member: "guestB" }, sfu);
    await host.voice(0);

    const late = await open(code, "guest", lateToken);
    expect(await late.voice(0)).toEqual([{ member: "guestB", session: "s1" }]);

    guest.ws.close(1000, "bye");
    expect(await host.voice(1)).toEqual([]);
  });

  it("answers a real request through the Worker", async () => {
    const response = await worker().fetch(`${base}/v1/rooms/ABC234/voice/leave`, { method: "POST" });
    expect(response.status).toBe(401);
  });
});
