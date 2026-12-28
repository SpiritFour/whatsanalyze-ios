/**
 * Stand-ins for what Nuxt provides on the website, for the web code running
 * in the app. Auto-imported by vite.config.js, as Nuxt auto-imports them.
 */
import { computed, defineComponent, h, mergeProps, reactive, ref, type Ref } from "vue";

/** The site's own URL, where the web code builds links or card footers. */
export const SITE = "https://whatsanalyze.com";

export const useRuntimeConfig = () => ({
  public: { baseUrl: SITE, wrappedAi: true, sharePictureBase: "https://share.whatsanalyze.com" },
});

type Target = string | { path?: string; query?: Record<string, unknown> };
/** English paths: the app's links to the site are few, and it finds the language itself. */
export const useLocalePath = () => <T extends Target>(target: T): T => target;

/** The page's address, as the site's pages read it: `route.query` is set by the entry (ai.ts). */
export const route = reactive({ path: "/", hash: "", query: {} as Record<string, string> });
export const useRoute = () => route;
export const useRouter = () => ({
  currentRoute: computed(() => route),
  push: async (target: Target) => void openLink(target),
  replace: async () => {},
});
export const definePageMeta = () => {};

/** The website's subscribe page: in the app its own paywall, as an app may not sell on a website. */
const SUBSCRIBE = "/subscribe";
const pathOf = (target: Target) =>
  (typeof target === "string" ? target : String(target?.path ?? "")).split(/[?#]/)[0].replace(/\/$/, "");
const post = (name: string, body: unknown = true) => {
  const handler = (window as any).webkit?.messageHandlers?.[name];
  handler?.postMessage(body);
  return !!handler;
};

/** Follows a link the app has a screen for; false for one it doesn't have. */
function openLink(target: Target): boolean {
  const path = pathOf(target);
  if (path === SUBSCRIBE) return post("unlock");
  if (AI_PAGE.test(path)) {
    const query = typeof target === "string" ? Object.fromEntries(new URL(target, SITE).searchParams) : (target?.query ?? {});
    return post("ai", { ask: typeof query.ask === "string" ? query.ask : null });
  }
  return false;
}

/** Leaving the story or a tool (e.g. "Choose another chat") goes back to the app. */
export const navigateTo = async (_target: unknown) => void post("close");

export const useHead = () => {};

/** Nuxt's app instance: the calls themselves go to the app (shims/firebase.ts). */
export const useNuxtApp = () => ({
  $functions: async () => null,
  $firebase: { addDoc: async () => Promise.reject(new Error("Not in the app")) },
});

export const tryUseNuxtApp = () => null;

/** Nuxt's shared state by key (useSharedChat on the tool pages). */
const states = new Map<string, Ref<unknown>>();
export function useState<T>(key: string, init?: () => T): Ref<T> {
  if (!states.has(key)) states.set(key, ref(init ? init() : undefined));
  return states.get(key) as Ref<T>;
}
export const useSeoMeta = () => {};

/** Persisting state belongs to the app, not to the web view. */
export const piniaPluginPersistedstate = {
  sessionStorage: () => undefined,
  localStorage: () => undefined,
  cookies: () => undefined,
};

/** The site's AI chat analysis, which the app has as its own AI screen. */
const AI_PAGE = /^\/tools\/ai-chat-analyzer\/?$/;

/**
 * Links to the website open in Safari through the app (see WebEmbed.swift).
 *
 * A link to the AI page (the results' AI chips and lenses, Wrapped's last
 * slide: `/tools/ai-chat-analyzer?ask=…`) opens the app's own AI screen
 * instead, with the question it names: the page posts `ai` with `{ ask }`.
 * The link's own click handler (handing the chat over, counting the click)
 * runs first, as on the site. A page whose app screen takes no `ai` message
 * keeps the link to the website.
 */
export const NuxtLink = defineComponent({
  name: "NuxtLink",
  props: { to: { type: [String, Object], default: "" } },
  setup(props, { slots, attrs }) {
    return () => {
      const target = props.to as Target;
      const path = pathOf(target);
      if (path === SUBSCRIBE || AI_PAGE.test(path)) {
        const open = (event: Event) => {
          event.preventDefault();
          // The page stays behind the screen that opens: back from it, a
          // chip should not look picked.
          (event.currentTarget as HTMLElement | null)?.blur();
          openLink(target);
        };
        return h("a", mergeProps(attrs, { href: "#", role: "button", onClick: open }), slots.default?.());
      }
      const to = typeof target === "string" ? target : path;
      const href = /^https?:/.test(to) ? to : `${SITE}${to}`;
      return h("a", { ...attrs, href, target: "_blank", rel: "noopener" }, slots.default?.());
    };
  },
});

export const ClientOnly = defineComponent({
  name: "ClientOnly",
  setup(_, { slots }) {
    return () => slots.default?.();
  },
});
