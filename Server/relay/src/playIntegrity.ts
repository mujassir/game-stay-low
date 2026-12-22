// Android sign-in: Google Play Integrity says the app and phone are genuine, and a key kept in
// the phone's secure hardware says it is the same phone each time. The counterpart of
// appAttest.ts. See README.md for the calls.

import { bytesEqual, fromBase64, sha256, toBase64Url, utf8 } from "./bytes";
import { derSignatureToRaw, pemToDer } from "./der";
import type { Env } from "./env";

/** The phone or app isn't what it should be; the message says which check failed. */
export class IntegrityError extends Error {}
/** Google couldn't answer, or our own set-up is wrong: not the player's fault. */
export class IntegrityUnavailable extends Error {}

type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

/** What the app signs to register, and to renew: never the same bytes for both. */
export const registerText = (challenge: string) => `staylow-register-v1\n${challenge}`;
export const renewText = (challenge: string) => `staylow-token-v1\n${challenge}`;

/** Ties Google's verdict to this challenge and this key. */
export async function requestHash(challenge: string, spki: Uint8Array): Promise<string> {
  return toBase64Url(await sha256(utf8(`${registerText(challenge)}\n${toBase64Url(spki)}`)));
}

/** An ECDSA P-256 signature as Android's Keystore makes it (DER, over SHA-256). */
export async function verifyPhoneSignature(spki: Uint8Array, signature: Uint8Array, text: string): Promise<boolean> {
  try {
    const key = await crypto.subtle.importKey("spki", spki, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
    return await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, derSignatureToRaw(signature, 32), utf8(text));
  } catch {
    return false;
  }
}

/** How old Google's verdict may be. */
const MAX_AGE_MS = 5 * 60 * 1000;

export interface IntegrityPayload {
  requestDetails?: { requestPackageName?: string; requestHash?: string; timestampMillis?: string | number };
  appIntegrity?: { appRecognitionVerdict?: string; packageName?: string; certificateSha256Digest?: string[] };
  deviceIntegrity?: { deviceRecognitionVerdict?: string[] };
}

export interface IntegrityExpected {
  packageName: string;
  /** SHA-256 of the certificates we sign with, base64url. */
  certificates: string[];
  requestHash: string;
}

/** Throws IntegrityError unless this is our app, from Play, on a genuine phone, for this request. */
export function checkVerdict(payload: IntegrityPayload, expected: IntegrityExpected, now = Date.now()): void {
  const { requestDetails: request, appIntegrity: app, deviceIntegrity: device } = payload;
  if (request?.requestPackageName !== expected.packageName) throw new IntegrityError("wrong app");
  if (request.requestHash !== expected.requestHash) throw new IntegrityError("wrong request");
  const age = now - Number(request.timestampMillis);
  if (!(age >= -60_000 && age <= MAX_AGE_MS)) throw new IntegrityError("old verdict");
  if (app?.appRecognitionVerdict !== "PLAY_RECOGNIZED") throw new IntegrityError("app not from Google Play");
  if (app.packageName !== expected.packageName) throw new IntegrityError("wrong app");
  const wanted = expected.certificates.map(fromBase64);
  const signed = (app.certificateSha256Digest ?? []).map(fromBase64);
  if (!signed.some((digest) => wanted.some((ours) => bytesEqual(ours, digest)))) throw new IntegrityError("wrong signing certificate");
  if (!device?.deviceRecognitionVerdict?.includes("MEETS_DEVICE_INTEGRITY")) throw new IntegrityError("device not certified");
}

interface ServiceAccount {
  client_email: string;
  private_key: string;
}

export class PlayIntegrity {
  private access?: { token: string; expires: number };

  constructor(
    private readonly packageName: string,
    private readonly certificates: string[],
    private readonly account: ServiceAccount,
    private readonly fetchImpl: Fetch = (input, init) => fetch(input, init),
  ) {}

  /** Asks Google what `integrityToken` says and checks it. */
  async verify(integrityToken: string, hash: string): Promise<void> {
    const url = `https://playintegrity.googleapis.com/v1/${this.packageName}:decodeIntegrityToken`;
    const response = await this.google(url, {
      method: "POST",
      headers: { Authorization: `Bearer ${await this.accessToken()}`, "Content-Type": "application/json" },
      body: JSON.stringify({ integrity_token: integrityToken }),
    });
    // 400: not a token Google made for this app.
    if (response.status === 400) throw new IntegrityError("bad integrity token");
    if (!response.ok) throw new IntegrityUnavailable(`decodeIntegrityToken ${response.status}`);
    const { tokenPayloadExternal } = (await response.json()) as { tokenPayloadExternal?: IntegrityPayload };
    checkVerdict(tokenPayloadExternal ?? {}, { packageName: this.packageName, certificates: this.certificates, requestHash: hash });
  }

  private async google(url: string, init: RequestInit): Promise<Response> {
    try {
      return await this.fetchImpl(url, init);
    } catch {
      throw new IntegrityUnavailable("Google unreachable");
    }
  }

  /** Google's access token for our service account; good for an hour. */
  private async accessToken(): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    if (this.access && this.access.expires > now + 60) return this.access.token;
    const encode = (value: unknown) => toBase64Url(utf8(JSON.stringify(value)));
    const audience = "https://oauth2.googleapis.com/token";
    const claims = {
      iss: this.account.client_email,
      scope: "https://www.googleapis.com/auth/playintegrity",
      aud: audience,
      iat: now,
      exp: now + 3600,
    };
    const body = `${encode({ alg: "RS256", typ: "JWT" })}.${encode(claims)}`;
    const key = await crypto.subtle.importKey(
      "pkcs8",
      pemToDer(this.account.private_key),
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const signature = toBase64Url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, utf8(body))));
    const response = await this.google(audience, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: `${body}.${signature}`,
      }).toString(),
    });
    if (!response.ok) throw new IntegrityUnavailable(`oauth token ${response.status}`);
    const { access_token: token, expires_in: seconds } = (await response.json()) as { access_token: string; expires_in: number };
    this.access = { token, expires: now + seconds };
    return token;
  }
}

let shared: PlayIntegrity | undefined;

/** Null while Android sign-in isn't set up here. */
export function playIntegrityFor(env: Env): PlayIntegrity | null {
  if (!env.ANDROID_PACKAGE || !env.ANDROID_CERTIFICATES || !env.PLAY_SERVICE_ACCOUNT) return null;
  // Kept between requests for its access token.
  shared ??= new PlayIntegrity(
    env.ANDROID_PACKAGE,
    env.ANDROID_CERTIFICATES.split(",").map((digest) => digest.trim()).filter(Boolean),
    JSON.parse(env.PLAY_SERVICE_ACCOUNT) as ServiceAccount,
  );
  return shared;
}
