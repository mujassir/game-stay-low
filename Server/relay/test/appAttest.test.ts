import { describe, expect, it } from "vitest";
import { AttestError, verifyAssertion, verifyAttestation } from "../src/appAttest";
import { APPLE_APP_ATTEST_ROOT_PEM } from "../src/appleRoot";
import { parseCertificate, pemToDer, verifySignedBy } from "../src/der";
import { fakeAssertion, fakeAttestation, makeChain } from "./fakeAttest";

const appId = "KMW97A6XG2.com.mujassir.staylow";
const challenge = "c1.1700000000.abc.def";

describe("Apple's root certificate", () => {
  it("parses and is self-signed with P-384", async () => {
    const root = parseCertificate(pemToDer(APPLE_APP_ATTEST_ROOT_PEM));
    expect(root.curve).toBe("1.3.132.0.34");
    expect(root.notAfter.getUTCFullYear()).toBe(2045);
    expect(await verifySignedBy(root, root)).toBe(true);
  });
});

describe("attestation", () => {
  it("accepts a well-formed attestation and returns the key", async () => {
    const chain = await makeChain();
    const fake = await fakeAttestation(chain, { appId, challenge });
    const result = await verifyAttestation({
      attestation: fake.attestation, keyId: fake.keyId, challenge, appId,
      environments: ["production"], rootDer: chain.rootDer,
    });
    expect(result.environment).toBe("production");
    expect(result.spki.length).toBeGreaterThan(60);
  });

  const rejects = async (message: RegExp, change: (input: Parameters<typeof verifyAttestation>[0]) => void, tamper?: "nonce" | "keyId" | "counter" | "issuer", environment?: "development") => {
    const chain = await makeChain();
    const fake = await fakeAttestation(chain, { appId, challenge, tamper, environment });
    const input = { attestation: fake.attestation, keyId: fake.keyId, challenge, appId, environments: ["production" as const], rootDer: chain.rootDer };
    change(input);
    await expect(verifyAttestation(input)).rejects.toThrow(message);
    await expect(verifyAttestation(input)).rejects.toBeInstanceOf(AttestError);
  };

  it("rejects another challenge", () => rejects(/nonce/, (i) => { i.challenge = "c1.other"; }));
  it("rejects another app", () => rejects(/wrong app/, (i) => { i.appId = "KMW97A6XG2.com.other"; }));
  it("rejects a key id that isn't this key", () => rejects(/key id/, (i) => { i.keyId = new Uint8Array(32); }));
  it("rejects a credential id that isn't the key id", () => rejects(/credential id/, () => {}, "keyId"));
  it("rejects a used key (counter above 0)", () => rejects(/counter/, () => {}, "counter"));
  it("rejects a tampered nonce", () => rejects(/nonce/, () => {}, "nonce"));
  it("rejects a credential certificate not signed by the intermediate", () => rejects(/intermediate/, () => {}, "issuer"));
  it("rejects the development environment on production", () => rejects(/environment/, () => {}, undefined, "development"));
  it("rejects a chain to a different root", async () => {
    const other = await makeChain();
    await rejects(/root/, (i) => { i.rootDer = other.rootDer; });
  });
  it("rejects a chain to Apple's root (it isn't Apple's)", () =>
    rejects(/root/, (i) => { i.rootDer = pemToDer(APPLE_APP_ATTEST_ROOT_PEM); }));
  it("rejects garbage", () => rejects(/CBOR/, (i) => { i.attestation = new Uint8Array([0xff, 0x00]); }));
});

describe("assertion", () => {
  it("accepts a newer counter and rejects a replay", async () => {
    const chain = await makeChain();
    const fake = await fakeAttestation(chain, { appId, challenge });
    const { spki } = await verifyAttestation({ attestation: fake.attestation, keyId: fake.keyId, challenge, appId, environments: ["production"], rootDer: chain.rootDer });
    const assertion = await fakeAssertion(fake.key.privateKey, { appId, clientData: "c1.next", counter: 1 });
    expect(await verifyAssertion({ assertion, clientData: "c1.next", spki, appId, lastCounter: 0 })).toBe(1);
    await expect(verifyAssertion({ assertion, clientData: "c1.next", spki, appId, lastCounter: 1 })).rejects.toThrow(/replayed/);
    await expect(verifyAssertion({ assertion, clientData: "c1.other", spki, appId, lastCounter: 0 })).rejects.toThrow(/signature/);
  });

  it("rejects another key's signature", async () => {
    const chain = await makeChain();
    const a = await fakeAttestation(chain, { appId, challenge });
    const b = await fakeAttestation(chain, { appId, challenge });
    const { spki } = await verifyAttestation({ attestation: a.attestation, keyId: a.keyId, challenge, appId, environments: ["production"], rootDer: chain.rootDer });
    const assertion = await fakeAssertion(b.key.privateKey, { appId, clientData: "x", counter: 1 });
    await expect(verifyAssertion({ assertion, clientData: "x", spki, appId, lastCounter: 0 })).rejects.toThrow(/signature/);
  });
});
