import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { generateKeyPairSync, type KeyObject } from "node:crypto";
import { defineConfig } from "vitest/config";

// Made up for each run: the tests stand in for Apple and Google.
const pem = (key: KeyObject) => key.export({ type: "pkcs8", format: "pem" }) as string;
const apnsKey = pem(generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey);
const googleKey = pem(generateKeyPairSync("rsa", { modulusLength: 2048 }).privateKey);
const pushKeys = {
  APNS_KEY: apnsKey,
  APNS_KEY_ID: "TESTKEY123",
  FCM_SERVICE_ACCOUNT: JSON.stringify({ client_email: "push@test", private_key: googleKey, project_id: "staylow-test" }),
};

// Linked accounts: the tests stand in for Apple, Google and the email service too.
const linkKeys = {
  LINK_SECRET: "test-link-secret",
  GOOGLE_CLIENT_IDS: "ios.test.apps.googleusercontent.com, android.test.apps.googleusercontent.com",
  PLAY_GAMES_CLIENT_ID: "games.test.apps.googleusercontent.com",
  PLAY_GAMES_CLIENT_SECRET: "games-secret",
  APPLE_SIGNIN_KEY: apnsKey,
  APPLE_SIGNIN_KEY_ID: "SIGNINKEY1",
  EMAIL_FROM: "Stay Low <codes@staylow.test>",
};

export default defineConfig(async () => ({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.jsonc" },
      miniflare: { bindings: { TOKEN_SECRET: "test-secret", ...pushKeys, ...linkKeys, TEST_MIGRATIONS: await readD1Migrations("./migrations") } },
    }),
  ],
}));
