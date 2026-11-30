/**
 * The iOS app's entry into the web app's results page. Native calls
 * `window.WhatsAnalyzeAnalytics.show({ text, locale })`; the export is parsed
 * and counted by the web's own Chat (utils/transformChatData.js), and the
 * web's own cards draw it, as components/charts/Results.vue does on the site.
 *
 * Posts `rendered` once the cards are on screen. Sharing a card (Share.vue
 * uses the Web Share API) goes to the app's share sheet through `share`.
 */
import { createApp, markRaw, nextTick } from "vue";
import { createPinia } from "pinia";
import { Chat } from "~/utils/transformChatData";
import AnalyticsApp, { chat } from "./AnalyticsApp.vue";
import "~/assets/tailwind.css";
import "~/assets/variables.scss";
import { createWebI18n, native, parseChatText, useLocale } from "./common";

export interface ShowRequest {
  text: string;
  locale: string;
}

/**
 * The card images go to the native share sheet: a web view's own
 * navigator.share is not on every iOS version, and its download fallback
 * goes nowhere in an app. Defined before the cards are made, as Share.vue
 * checks for it once, when it is created.
 */
if ((window as any).webkit?.messageHandlers?.share) {
  const toBase64 = async (blob: Blob) => {
    const bytes = new Uint8Array(await blob.arrayBuffer());
    let binary = "";
    for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return btoa(binary);
  };
  Object.defineProperty(navigator, "canShare", { configurable: true, value: (data?: ShareData) => !!data?.files?.length });
  Object.defineProperty(navigator, "share", {
    configurable: true,
    value: async (data: ShareData) => {
      const file = data.files?.[0];
      if (!file) return;
      native("share", { name: file.name, data: await toBase64(file), title: data.title ?? "" });
    },
  });
}

const i18n = createWebI18n();
const app = createApp(AnalyticsApp).use(createPinia()).use(i18n);
app.mount("#app");

/**
 * When the app asks for `height`, the page does not scroll itself: the app
 * puts it, as tall as its content, in its own scrolling screen under the
 * chat's header, and is told each time the content's height changes.
 */
let observer: ResizeObserver | null = null;
function reportHeight() {
  if (observer || !(window as any).webkit?.messageHandlers?.height) return;
  document.documentElement.classList.add("app-auto-height");
  const page = document.querySelector("#app") as HTMLElement;
  let last = 0;
  observer = new ResizeObserver(() => {
    const height = Math.ceil(page.getBoundingClientRect().height);
    if (height && height !== last) native("height", (last = height));
  });
  observer.observe(page);
}

(window as any).WhatsAnalyzeAnalytics = {
  async show(request: ShowRequest): Promise<boolean> {
    useLocale(i18n, request.locale);
    const messages = markRaw(await parseChatText(request.text));
    // Reactive, as on the site: GroupOthers regroups the people in place.
    chat.value = new Chat(messages);
    await nextTick();
    requestAnimationFrame(() => requestAnimationFrame(() => native("rendered")));
    reportHeight();
    return true;
  },
};
native("ready");
