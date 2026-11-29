import { fileURLToPath } from "node:url";
import { readdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";
import AutoImport from "unplugin-auto-import/vite";
import Components from "unplugin-vue-components/vite";

const here = fileURLToPath(new URL(".", import.meta.url));
const web = resolve(here, "web");
const shims = resolve(here, "src/shims");

/** Nuxt's component names for web/components, as scripts/closure.mjs finds them. */
const nuxtComponents = new Map();
(function index(dir, prefix) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const pascal = entry.name.replace(/\.vue$/, "").split(/[-_]/).map((p) => p[0].toUpperCase() + p.slice(1)).join("");
    if (entry.isDirectory()) index(join(dir, entry.name), [...prefix, pascal]);
    else if (entry.name.endsWith(".vue")) {
      // Nuxt drops a file-name prefix that repeats the folder name.
      const last = prefix[prefix.length - 1];
      const parts = last && pascal.startsWith(last) ? [...prefix.slice(0, -1), pascal] : [...prefix, pascal];
      nuxtComponents.set(parts.join(""), join(dir, entry.name));
    }
  }
})(resolve(web, "components"), []);

/**
 * Builds the pages the iOS app shows in its web view into
 * ../App/Resources/WebEmbed. `~` points at web/, the verbatim copy of the
 * whatsanalyze sources, exactly as Nuxt resolves it there; what Nuxt adds
 * around them (auto-imports, components by path, runtime config) is
 * recreated here, and the few parts that need the website's backend are
 * swapped for stand-ins in src/shims.
 */
export default defineConfig({
  root: here,
  base: "/",
  // The site's static/ folder (copied files plus the generated emoji sprite).
  publicDir: resolve(web, "static"),
  resolve: {
    alias: [
      // Stand-ins first: the app sends no analytics and has no share links.
      { find: /^~\/composables\/useAnalytics(\.ts)?$/, replacement: resolve(shims, "analytics.ts") },
      { find: /^~\/utils\/wrapped\/sharing\/firestore(\.ts)?$/, replacement: resolve(shims, "firestore.ts") },
      { find: /^~\//, replacement: `${web}/` },
      { find: /^#i18n$/, replacement: "vue-i18n" },
    ],
  },
  define: {
    "import.meta.client": "true",
    "import.meta.server": "false",
    "import.meta.dev": "false",
  },
  plugins: [
    vue(),
    // What Nuxt auto-imports on the site.
    AutoImport({
      imports: [
        "vue",
        "pinia",
        { "vue-i18n": ["useI18n"] },
        {
          [resolve(shims, "nuxt.ts")]: [
            "useRuntimeConfig",
            "useLocalePath",
            "navigateTo",
            "useHead",
            "useSeoMeta",
            "piniaPluginPersistedstate",
          ],
        },
        { [resolve(web, "stores/wrapped/stats.ts")]: ["useStatsStore"] },
        { [resolve(web, "stores/wrapped/userDataStore.ts")]: ["useUserDataStore"] },
      ],
      dts: false,
    }),
    // Components by path, as Nuxt names them: components/wrapped/Stories/
    // Cover.vue is <WrappedStoriesCover>, components/charts/Card.vue is
    // <ChartsCard>.
    Components({
      dirs: [],
      dts: false,
      resolvers: [
        (name) => (name === "NuxtLink" || name === "ClientOnly" ? { name, from: resolve(shims, "nuxt.ts") } : undefined),
        (name) => {
          const file = nuxtComponents.get(name.replace(/^Lazy(?=[A-Z])/, ""));
          return file ? { name: "default", from: file } : undefined;
        },
      ],
    }),
  ],
  build: {
    outDir: resolve(here, "../App/Resources/WebEmbed"),
    emptyOutDir: true,
    target: "safari17",
    assetsInlineLimit: 0,
    chunkSizeWarningLimit: 4000,
    rollupOptions: {
      input: {
        pdf: resolve(here, "pdf.html"),
        wrapped: resolve(here, "wrapped.html"),
        analytics: resolve(here, "analytics.html"),
      },
    },
  },
  worker: { format: "es" },
});
