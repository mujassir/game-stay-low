// Just enough DER (ASN.1) to read the X.509 certificates in an App Attest attestation:
// walk the tree, keep the raw bytes of each element, and verify ECDSA signatures.

export interface Asn1 {
  /** The identifier byte, e.g. 0x30 for SEQUENCE, 0xa3 for [3]. */
  tag: number;
  /** The whole element, header included (what a signature covers for tbsCertificate). */
  raw: Uint8Array;
  /** The content, without the header. */
  value: Uint8Array;
  /** Children, for constructed elements (SEQUENCE, SET and context tags). */
  children: Asn1[];
}

export function parseDer(bytes: Uint8Array): Asn1 {
  const [element, end] = parseAt(bytes, 0);
  if (end !== bytes.length) throw new Error("der: trailing bytes");
  return element;
}

function parseAt(bytes: Uint8Array, start: number): [Asn1, number] {
  if (start + 2 > bytes.length) throw new Error("der: truncated");
  const tag = bytes[start];
  if ((tag & 0x1f) === 0x1f) throw new Error("der: long tags not supported");
  let offset = start + 1;
  let length = bytes[offset++];
  if (length & 0x80) {
    const count = length & 0x7f;
    if (count === 0 || count > 4) throw new Error("der: bad length");
    length = 0;
    for (let i = 0; i < count; i++) {
      if (offset >= bytes.length) throw new Error("der: truncated");
      length = length * 256 + bytes[offset++];
    }
  }
  const end = offset + length;
  if (end > bytes.length) throw new Error("der: truncated");
  const value = bytes.subarray(offset, end);
  const children: Asn1[] = [];
  if (tag & 0x20) {
    let at = 0;
    while (at < value.length) {
      const [child, next] = parseAt(value, at);
      children.push(child);
      at = next;
    }
  }
  return [{ tag, raw: bytes.subarray(start, end), value, children }, end];
}

export const OID = {
  ecPublicKey: "1.2.840.10045.2.1",
  p256: "1.2.840.10045.3.1.7",
  p384: "1.3.132.0.34",
  ecdsaSha256: "1.2.840.10045.4.3.2",
  ecdsaSha384: "1.2.840.10045.4.3.3",
  /** Apple App Attest: the nonce in the credential certificate. */
  appAttestNonce: "1.2.840.113635.100.8.2",
} as const;

export function oidString(value: Uint8Array): string {
  const parts: number[] = [Math.floor(value[0] / 40), value[0] % 40];
  let n = 0;
  for (let i = 1; i < value.length; i++) {
    n = n * 128 + (value[i] & 0x7f);
    if (!(value[i] & 0x80)) {
      parts.push(n);
      n = 0;
    }
  }
  return parts.join(".");
}

export interface Certificate {
  tbs: Uint8Array;
  signatureAlgorithm: string;
  /** DER ECDSA-Sig-Value. */
  signature: Uint8Array;
  issuer: Uint8Array;
  subject: Uint8Array;
  notBefore: Date;
  notAfter: Date;
  /** SubjectPublicKeyInfo, ready for crypto.subtle.importKey("spki"). */
  spki: Uint8Array;
  curve: string;
  /** The public key point, uncompressed (0x04 | X | Y). */
  publicKey: Uint8Array;
  /** Extension OID → its OCTET STRING content. */
  extensions: Map<string, Uint8Array>;
}

export function parseCertificate(der: Uint8Array): Certificate {
  const cert = parseDer(der);
  const [tbs, sigAlg, sigValue] = cert.children;
  if (!tbs || !sigAlg || !sigValue || sigValue.tag !== 0x03) throw new Error("cert: bad structure");
  const fields = tbs.children;
  // An explicit version [0] comes first in v3 certificates.
  let i = fields[0]?.tag === 0xa0 ? 1 : 0;
  i++; // serialNumber
  i++; // signature AlgorithmIdentifier
  const issuer = fields[i++];
  const validity = fields[i++];
  const subject = fields[i++];
  const spki = fields[i++];
  if (!issuer || !validity || !subject || !spki) throw new Error("cert: bad tbs");
  const [alg, key] = spki.children;
  if (oidString(alg.children[0].value) !== OID.ecPublicKey) throw new Error("cert: not an EC key");
  const extensions = new Map<string, Uint8Array>();
  for (const field of fields.slice(i)) {
    if (field.tag !== 0xa3) continue;
    for (const ext of field.children[0]?.children ?? []) {
      const id = oidString(ext.children[0].value);
      const octets = ext.children[ext.children.length - 1];
      extensions.set(id, octets.value);
    }
  }
  return {
    tbs: tbs.raw,
    signatureAlgorithm: oidString(sigAlg.children[0].value),
    // BIT STRING: the first content byte counts unused bits (0 here).
    signature: sigValue.value.subarray(1),
    issuer: issuer.raw,
    subject: subject.raw,
    notBefore: parseTime(validity.children[0]),
    notAfter: parseTime(validity.children[1]),
    spki: spki.raw,
    curve: oidString(alg.children[1].value),
    publicKey: key.value.subarray(1),
    extensions,
  };
}

function parseTime(element: Asn1): Date {
  const text = new TextDecoder().decode(element.value);
  // UTCTime YYMMDDHHMMSSZ; GeneralizedTime YYYYMMDDHHMMSSZ.
  const full = element.tag === 0x17 ? (Number(text.slice(0, 2)) >= 50 ? "19" : "20") + text : text;
  const m = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(full);
  if (!m) throw new Error("cert: bad time");
  return new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]));
}

const curves: Record<string, { name: string; size: number }> = {
  [OID.p256]: { name: "P-256", size: 32 },
  [OID.p384]: { name: "P-384", size: 48 },
};

const hashes: Record<string, string> = {
  [OID.ecdsaSha256]: "SHA-256",
  [OID.ecdsaSha384]: "SHA-384",
};

/** The issuer's key signed this certificate. */
export async function verifySignedBy(cert: Certificate, issuer: Certificate): Promise<boolean> {
  const curve = curves[issuer.curve];
  const hash = hashes[cert.signatureAlgorithm];
  if (!curve || !hash) return false;
  const key = await crypto.subtle.importKey("spki", issuer.spki, { name: "ECDSA", namedCurve: curve.name }, false, ["verify"]);
  return crypto.subtle.verify({ name: "ECDSA", hash }, key, derSignatureToRaw(cert.signature, curve.size), cert.tbs);
}

/** WebCrypto wants r | s, each padded to the curve size; X.509 and App Attest use DER. */
export function derSignatureToRaw(der: Uint8Array, size: number): Uint8Array {
  const sequence = parseDer(der);
  const out = new Uint8Array(size * 2);
  sequence.children.slice(0, 2).forEach((integer, index) => {
    let bytes = integer.value;
    while (bytes.length > size && bytes[0] === 0) bytes = bytes.subarray(1);
    if (bytes.length > size) throw new Error("der: signature too long");
    out.set(bytes, index * size + size - bytes.length);
  });
  return out;
}

export function pemToDer(pem: string): Uint8Array {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
}
