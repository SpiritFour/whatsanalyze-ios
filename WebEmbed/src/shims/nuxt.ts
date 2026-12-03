/**
 * Stand-ins for what Nuxt provides on the website, for the web code running
 * in the app. Auto-imported by vite.config.js, as Nuxt auto-imports them.
 */
import { computed, defineComponent, h, mergeProps, ref, type Ref } from "vue";

/** The site's own URL, where the web code builds links or card footers. */
export const SITE = "https://whatsanalyze.com";

export const useRuntimeConfig = () => ({ public: { baseUrl: SITE } });
export const useLocalePath = () => (path: string) => path;

/** Leaving the story (e.g. "Unwrap another chat") goes back to the app. */
export const navigateTo = async (_target: unknown) => {
  (window as any).webkit?.messageHandlers?.close?.postMessage(true);
};

export const useHead = () => {};

/**
 * The website's subscribe page, which the AI report links to from a free
 * cloud preview's locked parts. In the app it opens the app's own paywall
 * (`NuxtLink` below): an app may not send anyone to buy on a website.
 */
export const useSubscribeLink = () => computed(() => SUBSCRIBE);
const SUBSCRIBE = "/subscribe";

/** Nuxt's app instance, as the AI coach asks it for `$functions`: the app calls them itself (shims/cloudModel.ts). */
export const useNuxtApp = () => ({ $functions: null });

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
      const target = props.to as string | { path?: string; query?: Record<string, unknown> };
      const to = typeof target === "string" ? target : String(target?.path ?? "");
      // The subscribe page: the app's paywall (`unlock`), never the website's.
      if (to.split(/[?#]/)[0].replace(/\/$/, "") === SUBSCRIBE) {
        const unlock = (window as any).webkit?.messageHandlers?.unlock;
        if (!unlock) return h("span", attrs, slots.default?.());
        const open = (event: Event) => {
          event.preventDefault();
          unlock.postMessage(true);
        };
        return h("a", mergeProps(attrs, { href: "#", role: "button", onClick: open }), slots.default?.());
      }
      const toApp = (window as any).webkit?.messageHandlers?.ai;
      if (toApp && AI_PAGE.test(to.split(/[?#]/)[0])) {
        const query = typeof target === "string" ? Object.fromEntries(new URL(target, SITE).searchParams) : (target?.query ?? {});
        const ask = typeof query.ask === "string" ? query.ask : null;
        const open = (event: Event) => {
          event.preventDefault();
          // The page stays behind the AI screen: back from it, the chip
          // should not look picked.
          (event.currentTarget as HTMLElement | null)?.blur();
          toApp.postMessage({ ask });
        };
        return h("a", mergeProps(attrs, { href: "#", role: "button", onClick: open }), slots.default?.());
      }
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
