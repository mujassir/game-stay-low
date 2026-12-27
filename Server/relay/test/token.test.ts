import { describe, expect, it } from "vitest";
import { CHALLENGE_TTL_SECONDS, checkChallenge, checkToken, makeChallenge, makeToken } from "../src/token";

const secret = "test-secret";

describe("challenges", () => {
  it("are good for five minutes", async () => {
    const now = 1_800_000_000;
    const challenge = await makeChallenge(secret, now);
    expect(await checkChallenge(secret, challenge, now + 10)).toBe(true);
    expect(await checkChallenge(secret, challenge, now + CHALLENGE_TTL_SECONDS + 1)).toBe(false);
  });

  it("must be ours", async () => {
    const challenge = await makeChallenge(secret);
    expect(await checkChallenge("other", challenge)).toBe(false);
    expect(await checkChallenge(secret, challenge.replace("c1.", "c1.1"))).toBe(false);
    expect(await checkChallenge(secret, "nonsense")).toBe(false);
  });
});

describe("tokens", () => {
  it("carry the player id until they expire", async () => {
    const now = 1_800_000_000;
    const { token, expiresAt } = await makeToken(secret, "player-1", "attest", now);
    expect(await checkToken(secret, token, now)).toEqual({ pid: "player-1", exp: expiresAt, kind: "attest" });
    expect(await checkToken(secret, token, expiresAt + 1)).toBeNull();
  });

  it("can't be changed or forged", async () => {
    const { token } = await makeToken(secret, "player-1", "dev");
    const [body, mac] = [token.slice(0, token.lastIndexOf(".")), token.slice(token.lastIndexOf(".") + 1)];
    const forged = btoa(JSON.stringify({ pid: "player-2", exp: 9e9, kind: "attest" })).replace(/=+$/, "");
    expect(await checkToken(secret, `t1.${forged}.${mac}`)).toBeNull();
    expect(await checkToken("other", token)).toBeNull();
    expect(await checkToken(secret, body)).toBeNull();
  });
});
