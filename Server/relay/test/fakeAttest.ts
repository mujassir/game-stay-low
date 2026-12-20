// A stand-in for Apple's App Attest in tests: our own root and intermediate, and a
// credential certificate and authenticator data built the way Apple documents them.

import { concat, sha256, utf8 } from "../src/bytes";

// MARK: DER

function length(n: number): Uint8Array {
  if (n < 0x80) return Uint8Array.of(n);
  const bytes: number[] = [];
  while (n > 0) {
    bytes.unshift(n & 0xff);
    n >>= 8;
  }
  return Uint8Array.of(0x80 | bytes.length, ...bytes);
}

const tlv = (tag: number, value: Uint8Array) => concat(Uint8Array.of(tag), length(value.length), value);
const seq = (...items: Uint8Array[]) => tlv(0x30, concat(...items));
const set = (...items: Uint8Array[]) => tlv(0x31, concat(...items));
const explicit = (n: number, inner: Uint8Array) => tlv(0xa0 | n, inner);
const octet = (bytes: Uint8Array) => tlv(0x04, bytes);
const bitString = (bytes: Uint8Array) => tlv(0x03, concat(Uint8Array.of(0), bytes));
const utf8String = (text: string) => tlv(0x0c, utf8(text));

function integer(bytes: Uint8Array): Uint8Array {
  let start = 0;
  while (start < bytes.length - 1 && bytes[start] === 0) start++;
  let body = bytes.subarray(start);
  if (body[0] & 0x80) body = concat(Uint8Array.of(0), body);
  return tlv(0x02, body);
}

function oid(text: string): Uint8Array {
  const parts = text.split(".").map(Number);
  const out = [parts[0] * 40 + parts[1]];
  for (const part of parts.slice(2)) {
    const chunk = [part & 0x7f];
    let n = part >> 7;
    while (n > 0) {
      chunk.unshift((n & 0x7f) | 0x80);
      n >>= 7;
    }
    out.push(...chunk);
  }
  return tlv(0x06, Uint8Array.from(out));
}

function utcTime(date: Date): Uint8Array {
  const iso = date.toISOString();
  const text = iso.slice(2, 4) + iso.slice(5, 7) + iso.slice(8, 10) + iso.slice(11, 13) + iso.slice(14, 16) + iso.slice(17, 19) + "Z";
  return tlv(0x17, utf8(text));
}

const name = (cn: string) => seq(set(seq(oid("2.5.4.3"), utf8String(cn))));

// MARK: CBOR

export function cbor(value: unknown): Uint8Array {
  const head = (major: number, n: number) =>
    n < 24 ? Uint8Array.of((major << 5) | n)
      : n < 256 ? Uint8Array.of((major << 5) | 24, n)
        : n < 65536 ? Uint8Array.of((major << 5) | 25, n >> 8, n & 0xff)
          : Uint8Array.of((major << 5) | 26, (n >>> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff);
  if (typeof value === "number") return head(0, value);
  if (typeof value === "string") return concat(head(3, utf8(value).length), utf8(value));
  if (value instanceof Uint8Array) return concat(head(2, value.length), value);
  if (Array.isArray(value)) return concat(head(4, value.length), ...value.map(cbor));
  const entries = Object.entries(value as Record<string, unknown>);
  return concat(head(5, entries.length), ...entries.flatMap(([k, v]) => [cbor(k), cbor(v)]));
}

// MARK: Keys and certificates

const EC = { name: "ECDSA", namedCurve: "P-256" } as const;

export async function newKeyPair(): Promise<CryptoKeyPair> {
  return (await crypto.subtle.generateKey(EC, true, ["sign", "verify"])) as CryptoKeyPair;
}

/** ECDSA-SHA256 over data, as DER (what certificates and App Attest carry). */
export async function signDer(key: CryptoKey, data: Uint8Array): Promise<Uint8Array> {
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, data));
  return seq(integer(raw.subarray(0, 32)), integer(raw.subarray(32)));
}

async function spki(key: CryptoKey): Promise<Uint8Array> {
  return new Uint8Array((await crypto.subtle.exportKey("spki", key)) as ArrayBuffer);
}

export async function makeCert(options: {
  subject: string;
  issuer: string;
  publicKey: CryptoKey;
  signer: CryptoKey;
  extensions?: [string, Uint8Array][];
  notAfter?: Date;
}): Promise<Uint8Array> {
  const algorithm = seq(oid("1.2.840.10045.4.3.2"));
  const extensions = options.extensions?.length
    ? [explicit(3, seq(...options.extensions.map(([id, value]) => seq(oid(id), octet(value)))))]
    : [];
  const tbs = seq(
    explicit(0, integer(Uint8Array.of(2))),
    integer(crypto.getRandomValues(new Uint8Array(8))),
    algorithm,
    name(options.issuer),
    seq(utcTime(new Date(Date.now() - 86_400_000)), utcTime(options.notAfter ?? new Date(Date.now() + 86_400_000 * 365))),
    name(options.subject),
    await spki(options.publicKey),
    ...extensions,
  );
  return seq(tbs, algorithm, bitString(await signDer(options.signer, tbs)));
}

export interface FakeChain {
  rootDer: Uint8Array;
  root: CryptoKeyPair;
  intermediate: CryptoKeyPair;
  intermediateDer: Uint8Array;
}

export async function makeChain(): Promise<FakeChain> {
  const root = await newKeyPair();
  const intermediate = await newKeyPair();
  return {
    root,
    intermediate,
    rootDer: await makeCert({ subject: "Test Root", issuer: "Test Root", publicKey: root.publicKey, signer: root.privateKey }),
    intermediateDer: await makeCert({ subject: "Test CA", issuer: "Test Root", publicKey: intermediate.publicKey, signer: root.privateKey }),
  };
}

const AAGUID = {
  production: concat(utf8("appattest"), new Uint8Array(7)),
  development: utf8("appattestdevelop"),
};

export interface FakeAttestation {
  attestation: Uint8Array;
  keyId: Uint8Array;
  key: CryptoKeyPair;
}

/** What DCAppAttestService.attestKey hands the app, for a new key. */
export async function fakeAttestation(chain: FakeChain, options: {
  appId: string;
  challenge: string;
  environment?: "production" | "development";
  /** Break one thing, to see it rejected. */
  tamper?: "nonce" | "keyId" | "counter" | "issuer";
}): Promise<FakeAttestation> {
  const key = await newKeyPair();
  const point = new Uint8Array((await crypto.subtle.exportKey("raw", key.publicKey)) as ArrayBuffer);
  const keyId = await sha256(point);
  const counter = options.tamper === "counter" ? Uint8Array.of(0, 0, 0, 1) : new Uint8Array(4);
  const credentialId = options.tamper === "keyId" ? new Uint8Array(32).fill(7) : keyId;
  const authData = concat(
    await sha256(utf8(options.appId)),
    Uint8Array.of(0x40),
    counter,
    AAGUID[options.environment ?? "production"],
    Uint8Array.of(0, credentialId.length),
    credentialId,
  );
  let nonce = await sha256(concat(authData, await sha256(utf8(options.challenge))));
  if (options.tamper === "nonce") nonce = await sha256(nonce);
  const signer = options.tamper === "issuer" ? (await newKeyPair()).privateKey : chain.intermediate.privateKey;
  const leaf = await makeCert({
    subject: "credential",
    issuer: "Test CA",
    publicKey: key.publicKey,
    signer,
    extensions: [["1.2.840.113635.100.8.2", seq(explicit(1, octet(nonce)))]],
  });
  const attestation = cbor({
    fmt: "apple-appattest",
    attStmt: { x5c: [leaf, chain.intermediateDer], receipt: new Uint8Array(4) },
    authData,
  });
  return { attestation, keyId, key };
}

/** What DCAppAttestService.generateAssertion hands the app. */
export async function fakeAssertion(key: CryptoKey, options: { appId: string; clientData: string; counter: number }): Promise<Uint8Array> {
  const counter = new Uint8Array(4);
  new DataView(counter.buffer).setUint32(0, options.counter);
  const authenticatorData = concat(await sha256(utf8(options.appId)), Uint8Array.of(0x40), counter);
  const nonce = await sha256(concat(authenticatorData, await sha256(utf8(options.clientData))));
  return cbor({ signature: await signDer(key, nonce), authenticatorData });
}
