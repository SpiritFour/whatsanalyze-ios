/**
 * The iOS app's entry into the web app's Wrapped story. Native calls
 * `window.WhatsAnalyzeWrapped.show({ text, title, locale, isSample })`; the
 * web's own parser computes the story (utils/wrapped/parsing) and the web's
 * own slides play it.
 */
import { createApp } from "vue";
import { createPinia } from "pinia";
import { parser } from "~/utils/wrapped/parsing";
import { useStatsStore } from "~/stores/wrapped/stats";
import WrappedApp from "./WrappedApp.vue";
import "~/assets/reset.css";
import "~/assets/tailwind.css";
import { bridgeShare, createWebI18n, parseChatText, useLocale } from "./common";
import { appPro } from "./aiState";
import { openMemory } from "./shims/library";

export interface ShowRequest {
  text: string;
  title: string;
  locale: string;
  isSample?: boolean;
  /** What the chat keeps (shims/library.ts). */
  memory?: string | null;
  pro?: boolean;
}

bridgeShare();
const i18n = createWebI18n();
const pinia = createPinia();
const app = createApp(WrappedApp).use(pinia).use(i18n);
app.mount("#app");

(window as any).WhatsAnalyzeWrapped = {
  async show(request: ShowRequest): Promise<boolean> {
    useLocale(i18n, request.locale);
    const file = new File([request.text], "_chat.txt", { type: "text/plain" });
    const result = await parser.run(file);
    appPro.value = !!request.pro;
    openMemory(request.memory, await parseChatText(request.text), request.title, request.isSample);
    const store = useStatsStore(pinia);
    store.isSample = !!request.isSample;
    store.result = result;
    return true;
  },
  /** Pro bought or unlocked while the story is open. */
  update(request: { pro?: boolean }) {
    appPro.value = !!request.pro;
    return true;
  },
};
(window as any).webkit?.messageHandlers?.ready?.postMessage(true);
