/**
 * Stand-ins for what Nuxt provides on the website, for the web code running
 * in the app. Auto-imported by vite.config.js, as Nuxt auto-imports them.
 */
import { computed, defineComponent, h, ref, type Ref } from "vue";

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
 * cloud preview's locked parts. The app makes no previews (its readings are
 * whole, on the device), so the link is never shown.
 */
export const useSubscribeLink = () => computed(() => `${SITE}/subscribe`);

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

/** Links to the website open in Safari through the app (see WebEmbed.swift). */
export const NuxtLink = defineComponent({
  name: "NuxtLink",
  props: { to: { type: [String, Object], default: "" } },
  setup(props, { slots, attrs }) {
    return () => {
      const to = typeof props.to === "string" ? props.to : String((props.to as any)?.path ?? "");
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
