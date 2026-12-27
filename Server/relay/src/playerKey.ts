// One Durable Object per App Attest key (named by its key id), or per Android phone's key: the key's public key, its
// assertion counter and the player id it was given. A few rows; written on register and
// on each token refresh (about once a month per player).

import { DurableObject } from "cloudflare:workers";
import { AttestError, verifyAssertion } from "./appAttest";
import { fromBase64, randomBytes, toBase64Url } from "./bytes";
import type { Env } from "./env";
import { renewText, verifyPhoneSignature } from "./playIntegrity";
import { CHALLENGE_TTL_SECONDS } from "./token";

interface KeyRecord {
  spki: string;
  counter: number;
  pid: string;
  environment: string;
  registered: number;
}

export type AssertResult = { ok: true; pid: string } | { ok: false; reason: string };

export class PlayerKey extends DurableObject<Env> {
  /** Stores a newly attested key; the same key can't be registered twice. */
  register(spki: Uint8Array, environment: string): { ok: true; pid: string } | { ok: false; reason: string } {
    if (this.ctx.storage.kv.get<KeyRecord>("key")) return { ok: false, reason: "already registered" };
    const record: KeyRecord = {
      spki: toBase64Url(spki),
      counter: 0,
      pid: toBase64Url(randomBytes(12)),
      environment,
      registered: Date.now(),
    };
    this.ctx.storage.kv.put("key", record);
    return { ok: true, pid: record.pid };
  }

  /** Checks an assertion by this key and moves its counter on. */
  async assert(assertion: Uint8Array, clientData: string): Promise<AssertResult> {
    const record = this.ctx.storage.kv.get<KeyRecord>("key");
    if (!record) return { ok: false, reason: "unknown key" };
    let counter: number;
    try {
      counter = await verifyAssertion({
        assertion,
        clientData,
        spki: fromBase64(record.spki),
        appId: this.env.APP_ID,
        lastCounter: record.counter,
      });
    } catch (error) {
      return { ok: false, reason: error instanceof AttestError ? error.message : "bad assertion" };
    }
    // Another assertion may have landed while this one was checked: read again (synchronous).
    const latest = this.ctx.storage.kv.get<KeyRecord>("key")!;
    if (counter <= latest.counter) return { ok: false, reason: "replayed assertion" };
    this.ctx.storage.kv.put("key", { ...latest, counter });
    return { ok: true, pid: latest.pid };
  }

  /** Android: this phone's key signed `challenge`. Keystore keys have no counter, so used challenges are kept. */
  async renew(signature: Uint8Array, challenge: string): Promise<AssertResult> {
    const record = this.ctx.storage.kv.get<KeyRecord>("key");
    if (!record) return { ok: false, reason: "unknown key" };
    if (!(await verifyPhoneSignature(fromBase64(record.spki), signature, renewText(challenge)))) {
      return { ok: false, reason: "signature check failed" };
    }
    // From here on synchronous: two of the same can't both get through.
    const now = Date.now();
    const used = Object.entries(this.ctx.storage.kv.get<Record<string, number>>("used") ?? {}).filter(([, until]) => until > now);
    if (used.some(([text]) => text === challenge)) return { ok: false, reason: "replayed challenge" };
    // A little longer than a challenge lives.
    used.push([challenge, now + (CHALLENGE_TTL_SECONDS + 60) * 1000]);
    this.ctx.storage.kv.put("used", Object.fromEntries(used));
    return { ok: true, pid: record.pid };
  }
}
