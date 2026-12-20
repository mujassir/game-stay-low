// One Durable Object per App Attest key (named by its key id): the key's public key, its
// assertion counter and the player id it was given. A few rows; written on register and
// on each token refresh (about once a month per player).

import { DurableObject } from "cloudflare:workers";
import { AttestError, verifyAssertion } from "./appAttest";
import { fromBase64, randomBytes, toBase64Url } from "./bytes";
import type { Env } from "./env";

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
}
