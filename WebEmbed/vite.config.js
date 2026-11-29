import { fileURLToPath } from "node:url";
import { resolve } from "node:path";
import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";
import AutoImport from "unplugin-auto-import/vite";
import Components from "unplugin-vue-components/vite";

const here = fileURLToPath(new URL(".", import.meta.url));
const web = resolve(here, "web");
const shims = resolve(here, "src/shims");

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
    // Cover.vue is <WrappedStoriesCover>.
    Components({
      dirs: [resolve(web, "components/wrapped")],
      directoryAsNamespace: true,
      collapseSamePrefixes: true,
      globalNamespaces: [],
      dts: false,
      resolvers: [
        (name) => (name === "NuxtLink" || name === "ClientOnly" ? { name, from: resolve(shims, "nuxt.ts") } : undefined),
        // The folder itself is the "Wrapped" prefix on the site.
        (name) => {
          if (!name.startsWith("Wrapped")) return undefined;
          const rest = name.slice("Wrapped".length);
          const path = rest.startsWith("Stories") ? `Stories/${rest.slice("Stories".length)}` : rest;
          return { name: "default", from: resolve(web, `components/wrapped/${path}.vue`) };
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
      },
    },
  },
  worker: { format: "es" },
});
