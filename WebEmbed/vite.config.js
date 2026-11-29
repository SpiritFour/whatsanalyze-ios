import { fileURLToPath } from "node:url";
import { resolve } from "node:path";
import { defineConfig } from "vite";

const here = fileURLToPath(new URL(".", import.meta.url));

/**
 * Builds the pages the iOS app shows in its web view into
 * ../App/Resources/WebEmbed. `~` points at web/, the verbatim copy of the
 * whatsanalyze sources, exactly as Nuxt resolves it there.
 */
export default defineConfig({
  root: here,
  base: "/",
  publicDir: resolve(here, "static"),
  resolve: {
    alias: { "~": resolve(here, "web") },
  },
  build: {
    outDir: resolve(here, "../App/Resources/WebEmbed"),
    emptyOutDir: true,
    target: "safari17",
    assetsInlineLimit: 0,
    rollupOptions: {
      input: { pdf: resolve(here, "pdf.html") },
    },
  },
  worker: { format: "es" },
});
