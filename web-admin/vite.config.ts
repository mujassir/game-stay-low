import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// Built into dist/admin, as the Worker serves dist/ at the root of staylow.io.
export default defineConfig({
  root: "web",
  base: "/admin/",
  plugins: [react()],
  build: { outDir: "../dist/admin", emptyOutDir: true },
});
