// Google's access tokens for a service account, for Play Integrity and Firebase Cloud Messaging.

import { toBase64Url, utf8 } from "./bytes";
import { pemToDer } from "./der";

export type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

export interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
}

/** A JWT's first two parts, before its signature. */
export const jwtBody = (header: unknown, claims: unknown) => {
  const encode = (value: unknown) => toBase64Url(utf8(JSON.stringify(value)));
  return `${encode(header)}.${encode(claims)}`;
};

export class GoogleAccess {
  private access?: { token: string; expires: number };

  constructor(
    private readonly account: ServiceAccount,
    private readonly scope: string,
    private readonly fetchImpl: Fetch,
  ) {}

  /** Good for an hour; the same one until then. Throws when Google can't be reached or says no. */
  async token(): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    if (this.access && this.access.expires > now + 60) return this.access.token;
    const audience = "https://oauth2.googleapis.com/token";
    const body = jwtBody({ alg: "RS256", typ: "JWT" }, { iss: this.account.client_email, scope: this.scope, aud: audience, iat: now, exp: now + 3600 });
    const key = await crypto.subtle.importKey(
      "pkcs8",
      pemToDer(this.account.private_key),
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const signature = toBase64Url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, utf8(body))));
    const response = await this.fetchImpl(audience, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: `${body}.${signature}`,
      }).toString(),
    });
    if (!response.ok) throw new Error(`oauth token ${response.status}`);
    const { access_token: token, expires_in: seconds } = (await response.json()) as { access_token: string; expires_in: number };
    this.access = { token, expires: now + seconds };
    return token;
  }
}
