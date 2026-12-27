// Cloudflare Realtime SFU (#63): voice chat for a room. The relay holds the SFU app secret
// and makes every SFU call; the app only does WebRTC with the SFU and asks the relay to
// publish its microphone or to subscribe to the others'. See README.md.

import { quietWhenSilent } from "./quietVoice";

export const SFU_API = "https://rtc.live.cloudflare.com/v1";
/** The one track each player publishes. */
export const MIC_TRACK = "mic";

export interface SessionDescription {
  type: "offer" | "answer";
  sdp: string;
}

export class SfuError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
  }
}

type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

export class Sfu {
  constructor(
    private readonly appId: string,
    private readonly secret: string,
    private readonly fetchImpl: Fetch = (input, init) => fetch(input, init),
    private readonly base = SFU_API,
  ) {}

  /** A new session with our microphone track published from the app's offer. */
  async publish(offer: SessionDescription, mid: string): Promise<{ session: string; answer: SessionDescription }> {
    const created = await this.call("POST", "/sessions/new");
    const session = created.sessionId;
    if (typeof session !== "string") throw new SfuError("no session", 502);
    const result = await this.call("POST", `/sessions/${session}/tracks/new`, {
      sessionDescription: offer,
      tracks: [{ location: "local", mid, trackName: MIC_TRACK }],
    });
    trackErrors(result);
    const answer = result.sessionDescription as SessionDescription | undefined;
    if (answer?.type !== "answer") throw new SfuError("no answer", 502);
    return { session, answer: { type: "answer", sdp: quietWhenSilent(answer.sdp) } };
  }

  /** Others' microphones into our session: the SFU's offer, and the mid of each track. */
  async subscribe(
    session: string,
    publishers: string[],
  ): Promise<{ offer?: SessionDescription; tracks: { session: string; mid: string }[] }> {
    const result = await this.call("POST", `/sessions/${session}/tracks/new`, {
      tracks: publishers.map((publisher) => ({ location: "remote", sessionId: publisher, trackName: MIC_TRACK })),
    });
    const tracks: { session: string; mid: string }[] = [];
    const listed = Array.isArray(result.tracks) ? (result.tracks as Record<string, unknown>[]) : [];
    for (const track of listed) {
      if (track.errorCode || typeof track.mid !== "string" || typeof track.sessionId !== "string") continue;
      tracks.push({ session: track.sessionId, mid: track.mid });
    }
    const offer = result.sessionDescription as SessionDescription | undefined;
    return { offer: offer?.type === "offer" ? { type: "offer", sdp: quietWhenSilent(offer.sdp) } : undefined, tracks };
  }

  /** The app's answer to an SFU offer. */
  async answer(session: string, answer: SessionDescription): Promise<void> {
    await this.call("PUT", `/sessions/${session}/renegotiate`, { sessionDescription: answer });
  }

  /** Stop receiving tracks (a player left voice): no new SDP needed. */
  async close(session: string, mids: string[]): Promise<void> {
    if (mids.length === 0) return;
    await this.call("PUT", `/sessions/${session}/tracks/close`, { tracks: mids.map((mid) => ({ mid })), force: true });
  }

  private async call(method: string, path: string, body?: unknown): Promise<Record<string, unknown>> {
    const response = await this.fetchImpl(`${this.base}/apps/${this.appId}${path}`, {
      method,
      headers: { Authorization: `Bearer ${this.secret}`, "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    let result: Record<string, unknown> = {};
    try {
      result = (await response.json()) as Record<string, unknown>;
    } catch {
      // No body.
    }
    if (!response.ok || result.errorCode) {
      const reason = typeof result.errorDescription === "string" ? result.errorDescription : `SFU ${response.status}`;
      throw new SfuError(reason, response.status >= 500 || response.ok ? 502 : 400);
    }
    return result;
  }
}

function trackErrors(result: Record<string, unknown>) {
  const tracks = Array.isArray(result.tracks) ? (result.tracks as Record<string, unknown>[]) : [];
  const failed = tracks.find((track) => track.errorCode);
  if (failed) throw new SfuError(String(failed.errorDescription ?? failed.errorCode), 400);
}
