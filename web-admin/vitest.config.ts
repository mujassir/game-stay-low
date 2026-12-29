import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { mkdirSync } from "node:fs";
import { defineConfig } from "vitest/config";

// The tests don't need a build, only the folder.
mkdirSync("dist", { recursive: true });

export default defineConfig(async () => ({
  root: ".",
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.jsonc" },
      miniflare: {
        bindings: {
          ADMIN_MIGRATIONS: await readD1Migrations("./migrations"),
          GAME_MIGRATIONS: await readD1Migrations("../Server/relay/migrations"),
        },
      },
    }),
  ],
}));
