import { fileURLToPath } from "node:url";
import { readdirSync, readFileSync, statSync } from "node:fs";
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

/** Every "mdi-…" icon name in the copied web files and the app's own pages, for src/shims/VIcon.ts. */
function mdiIcons() {
  const id = "virtual:mdi-icons";
  const names = new Set();
  const scan = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const file = join(dir, entry.name);
      if (entry.isDirectory()) scan(file);
      else if (/\.(vue|ts|js)$/.test(entry.name) && statSync(file).size < 2_000_000) {
        for (const m of readFileSync(file, "utf8").matchAll(/\bmdi-[a-z0-9]+(?:-[a-z0-9]+)*/g)) names.add(m[0]);
      }
    }
  };
  scan(web);
  scan(resolve(here, "src"));
  const camel = (name) => name.replace(/-([a-z0-9])/g, (_, c) => c.toUpperCase());
  return {
    name: "mdi-icons",
    resolveId: (source) => (source === id ? `\0${id}` : undefined),
    async load(resolved) {
      if (resolved !== `\0${id}`) return undefined;
      const mdi = await import("@mdi/js");
      const known = [...names].filter((name) => mdi[camel(name)]);
      return `import { ${known.map(camel).join(", ")} } from "@mdi/js";\nexport default { ${known
        .map((name) => `"${name}": ${camel(name)}`)
        .join(", ")} };`;
    },
  };
}

/**
 * Stand-ins for the parts of the site's tool pages the app does not show,
 * by component name (src/shims/landing.ts).
 */
const landing = resolve(shims, "landing.ts");
const toolStandIns = {
  LandingSection: "LandingSection",
  LandingHero: "LandingHero",
  LandingCards: "Nothing",
  LandingSteps: "Nothing",
  LandingFaq: "Nothing",
  LandingCta: "Nothing",
  LandingButton: "Nothing",
  LandingQuotes: "Nothing",
  LandingDocMock: "Nothing",
  LibraryOffer: "Nothing",
  AiExamples: "Nothing",
  AiHowItWorks: "Nothing",
  MessengerExportSteps: "Nothing",
  LandingMessengerExportSteps: "Nothing",
};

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
      // Stand-ins first. Analytics go to the app, which has no crash reports.
      { find: /^~\/composables\/useAnalytics(\.ts)?$/, replacement: resolve(shims, "analytics.ts") },
      { find: /^~\/utils\/sentry(\.ts)?$/, replacement: resolve(shims, "sentry.ts") },
      // Cloud Functions and share links go through the app.
      { find: /^firebase\/(app|functions|firestore\/lite)$/, replacement: resolve(shims, "firebase.ts") },
      // The app hands the pages its chat, and what is kept with it.
      { find: /^~\/components\/tools\/ToolDropzone\.vue$/, replacement: resolve(shims, "ToolDropzone.vue") },
      { find: /^~\/components\/landing\/ChatHero\.vue$/, replacement: resolve(shims, "ChatHero.vue") },
      { find: /^~\/composables\/useLibrary(\.ts)?$/, replacement: resolve(shims, "library.ts") },
      { find: /^~\/stores\/subscription(\.ts)?$/, replacement: resolve(shims, "subscription.ts") },
      { find: /^~\/composables\/useAiFlow(\.ts)?$/, replacement: resolve(shims, "aiFlow.ts") },
      { find: /^~\/components\/(library\/LibraryOffer|situations\/what-to-reply\/ReplyExample)\.vue$/, replacement: resolve(shims, "Nothing.vue") },
      // Apple's on-device model instead of a downloaded one.
      { find: /^~\/utils\/ai\/localModel(\.ts)?$/, replacement: resolve(shims, "localModel.ts") },
      { find: /^@mlc-ai\/web-llm$/, replacement: resolve(shims, "webllm.ts") },
      { find: /^#imports$/, replacement: resolve(shims, "nuxt.ts") },
      { find: /^#harfbuzz$/, replacement: resolve(here, "node_modules/harfbuzzjs/dist/harfbuzz.js") },
      { find: /^~\//, replacement: `${web}/` },
      { find: /^#i18n$/, replacement: "vue-i18n" },
    ],
  },
  define: {
    "import.meta.client": "true",
    "import.meta.server": "false",
    "import.meta.dev": "false",
    // Links the pages make are the website's (share links).
    "window.location.origin": JSON.stringify("https://whatsanalyze.com"),
  },
  plugins: [
    mdiIcons(),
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
            "useState",
            "useNuxtApp",
            "useRoute",
            "useRouter",
            "definePageMeta",
          ],
        },
        { [resolve(web, "composables/useToolPage.ts")]: ["useToolBreadcrumbs", "useToolSchema", "useBreadcrumbSchema"] },
        // The results' AI card and lenses hand the chat to the AI page by it.
        { [resolve(web, "composables/useChatTool.ts")]: ["useSharedChat"] },
        { [resolve(web, "composables/useSubscribeLink.ts")]: ["useSubscribeLink"] },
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
        (name) => (name === "VIcon" ? { name: "default", from: resolve(shims, "VIcon.ts") } : undefined),
        (name) => (name === "VProgressLinear" ? { name: "default", from: resolve(shims, "VProgressLinear.ts") } : undefined),
        (name) => (toolStandIns[name] ? { name: toolStandIns[name], from: landing } : undefined),
        (name) => {
          const file = nuxtComponents.get(name.replace(/^Lazy(?=[A-Z])/, ""));
          return file ? { name: "default", from: file } : undefined;
        },
      ],
    }),
  ],
  // As nuxt.config.js: the theme's variables and mixins in every component's SCSS.
  css: {
    preprocessorOptions: {
      scss: { additionalData: `@use "${web}/assets/_theme-variables.scss" as *;\n` },
    },
  },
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
        tools: resolve(here, "tools.html"),
        preview: resolve(here, "preview.html"),
        ai: resolve(here, "ai.html"),
      },
    },
  },
  worker: { format: "es" },
});
