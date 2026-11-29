/**
 * The iOS app's entry into the web app's Wrapped story. Native calls
 * `window.WhatsAnalyzeWrapped.show({ text, title, locale, isSample })`; the
 * web's own parser computes the story (utils/wrapped/parsing) and the web's
 * own slides play it.
 */
import { createApp } from "vue";
import { createPinia } from "pinia";
import { createI18n } from "vue-i18n";
import { messages } from "~/utils/translations.js";
import { wrappedMessages } from "~/utils/wrapped/translations.js";
import { parser } from "~/utils/wrapped/parsing";
import { useStatsStore } from "~/stores/wrapped/stats";
import WrappedApp from "./WrappedApp.vue";
import "~/assets/tailwind.css";

export interface ShowRequest {
  text: string;
  title: string;
  locale: string;
  isSample?: boolean;
}

const i18n = createI18n({
  legacy: false,
  locale: "en",
  fallbackLocale: "en",
  warnHtmlMessage: false,
  missingWarn: false,
  fallbackWarn: false,
  // As i18n/i18n.config.js merges them on the site.
  messages: Object.fromEntries(
    Object.entries(messages).map(([locale, localeMessages]) => [
      locale,
      { ...(localeMessages as object), ...((wrappedMessages as any)[locale] || (wrappedMessages as any).en) },
    ]),
  ) as any,
});

const pinia = createPinia();
const app = createApp(WrappedApp).use(pinia).use(i18n);
app.mount("#app");

(window as any).WhatsAnalyzeWrapped = {
  async show(request: ShowRequest): Promise<boolean> {
    const locale = (i18n.global.availableLocales as string[]).includes(request.locale) ? request.locale : "en";
    i18n.global.locale.value = locale as any;
    document.documentElement.lang = locale;
    const file = new File([request.text], "_chat.txt", { type: "text/plain" });
    const result = await parser.run(file);
    const store = useStatsStore(pinia);
    store.isSample = !!request.isSample;
    store.result = result;
    return true;
  },
};
(window as any).webkit?.messageHandlers?.ready?.postMessage(true);
