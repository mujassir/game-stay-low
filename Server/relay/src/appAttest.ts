// App Attest, checked on the server as Apple describes in "Validating apps that connect
// to your server": an attestation once per key (registers it), then assertions signed by it.

import { decodeCbor, field } from "./cbor";
import { OID, parseCertificate, parseDer, verifySignedBy, derSignatureToRaw, type Asn1 } from "./der";
import { bytesEqual, concat, sha256, utf8 } from "./bytes";

export type AttestEnvironment = "production" | "development";

const AAGUID: Record<AttestEnvironment, Uint8Array> = {
  production: concat(utf8("appattest"), new Uint8Array(7)),
  development: utf8("appattestdevelop"),
};

export class AttestError extends Error {}

export interface AttestedKey {
  /** SubjectPublicKeyInfo of the key, for checking later assertions. */
  spki: Uint8Array;
  environment: AttestEnvironment;
}

export interface AttestationInput {
  attestation: Uint8Array;
  /** The key's id from DCAppAttestService: SHA-256 of its public key. */
  keyId: Uint8Array;
  /** The server's challenge; the app attests SHA-256 of its UTF-8 bytes. */
  challenge: string;
  /** Team ID + "." + bundle ID. */
  appId: string;
  environments: AttestEnvironment[];
  rootDer: Uint8Array;
  now?: Date;
}

export async function verifyAttestation(input: AttestationInput): Promise<AttestedKey> {
  const now = input.now ?? new Date();
  let object;
  try {
    object = decodeCbor(input.attestation);
  } catch {
    throw new AttestError("attestation is not CBOR");
  }
  if (field(object, "fmt") !== "apple-appattest") throw new AttestError("wrong format");
  const statement = field(object, "attStmt");
  const x5c = field(statement ?? null, "x5c");
  const authData = field(object, "authData");
  if (!Array.isArray(x5c) || x5c.length < 2 || !(authData instanceof Uint8Array)) {
    throw new AttestError("missing certificates or authenticator data");
  }
  if (!(x5c[0] instanceof Uint8Array) || !(x5c[1] instanceof Uint8Array)) throw new AttestError("bad certificates");

  // 1. The credential certificate chains up to Apple's App Attestation root.
  let leaf, intermediate, root;
  try {
    leaf = parseCertificate(x5c[0]);
    intermediate = parseCertificate(x5c[1]);
    root = parseCertificate(input.rootDer);
  } catch {
    throw new AttestError("unreadable certificate");
  }
  for (const cert of [leaf, intermediate, root]) {
    if (now < cert.notBefore || now > cert.notAfter) throw new AttestError("certificate expired or not yet valid");
  }
  if (!bytesEqual(intermediate.issuer, root.subject) || !(await verifySignedBy(intermediate, root))) {
    throw new AttestError("intermediate not signed by the App Attest root");
  }
  if (!bytesEqual(leaf.issuer, intermediate.subject) || !(await verifySignedBy(leaf, intermediate))) {
    throw new AttestError("credential certificate not signed by the intermediate");
  }

  // 2–4. The nonce in the certificate covers this authenticator data and challenge.
  const clientDataHash = await sha256(utf8(input.challenge));
  const nonce = await sha256(concat(authData, clientDataHash));
  const extension = leaf.extensions.get(OID.appAttestNonce);
  if (!extension || !bytesEqual(findOctetString(parseDer(extension)) ?? new Uint8Array(), nonce)) {
    throw new AttestError("nonce mismatch");
  }

  // 5. The key id is the hash of the certified public key.
  if (!bytesEqual(await sha256(leaf.publicKey), input.keyId)) throw new AttestError("key id mismatch");

  // 6–9. Authenticator data: this app, a fresh key, the environment, the same key id.
  if (authData.length < 55) throw new AttestError("authenticator data too short");
  if (!bytesEqual(authData.subarray(0, 32), await sha256(utf8(input.appId)))) throw new AttestError("wrong app");
  if (readCounter(authData) !== 0) throw new AttestError("counter must start at 0");
  const aaguid = authData.subarray(37, 53);
  const environment = (Object.keys(AAGUID) as AttestEnvironment[]).find((env) => bytesEqual(AAGUID[env], aaguid));
  if (!environment || !input.environments.includes(environment)) throw new AttestError("environment not allowed");
  const idLength = (authData[53] << 8) | authData[54];
  if (!bytesEqual(authData.subarray(55, 55 + idLength), input.keyId)) throw new AttestError("credential id mismatch");

  return { spki: leaf.spki, environment };
}

export interface AssertionInput {
  assertion: Uint8Array;
  /** What the app signed; it passes SHA-256 of these UTF-8 bytes to generateAssertion. */
  clientData: string;
  spki: Uint8Array;
  appId: string;
  lastCounter: number;
}

/** Checks an assertion; returns its counter, which the caller stores. */
export async function verifyAssertion(input: AssertionInput): Promise<number> {
  let object;
  try {
    object = decodeCbor(input.assertion);
  } catch {
    throw new AttestError("assertion is not CBOR");
  }
  const signature = field(object, "signature");
  const authData = field(object, "authenticatorData");
  if (!(signature instanceof Uint8Array) || !(authData instanceof Uint8Array) || authData.length < 37) {
    throw new AttestError("bad assertion");
  }
  const clientDataHash = await sha256(utf8(input.clientData));
  const nonce = await sha256(concat(authData, clientDataHash));
  const key = await crypto.subtle.importKey("spki", input.spki, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  let raw;
  try {
    raw = derSignatureToRaw(signature, 32);
  } catch {
    throw new AttestError("bad signature");
  }
  if (!(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, raw, nonce))) {
    throw new AttestError("signature check failed");
  }
  if (!bytesEqual(authData.subarray(0, 32), await sha256(utf8(input.appId)))) throw new AttestError("wrong app");
  const counter = readCounter(authData);
  if (counter <= input.lastCounter) throw new AttestError("replayed assertion");
  return counter;
}

function readCounter(authData: Uint8Array): number {
  return new DataView(authData.buffer, authData.byteOffset + 33, 4).getUint32(0);
}

/** The nonce extension is SEQUENCE { [1] { OCTET STRING } }: the first OCTET STRING found. */
function findOctetString(node: Asn1): Uint8Array | undefined {
  if (node.tag === 0x04) return node.value;
  for (const child of node.children) {
    const found = findOctetString(child);
    if (found) return found;
  }
  return undefined;
}
