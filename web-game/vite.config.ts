import { defineConfig } from "vitest/config";

export default defineConfig({
  // Rooms and sounds are fetched by name, so small files must not become data: addresses either.
  build: { assetsInlineLimit: 0 },
  test: { include: ["test/**/*.test.ts"] },
});
