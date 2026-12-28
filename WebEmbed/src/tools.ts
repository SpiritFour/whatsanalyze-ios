/**
 * The iOS app's entry into the site's tool pages (pages/tools/*.vue): the
 * page itself, verbatim, given the app's chat. Native calls
 * `window.WhatsAnalyzeTools.show({ tool, text, locale })` and gets
 * `rendered` once the results are on screen.
 *
 * Only the tools that work on the device: not the AI ones, which need the
 * website's backend or a downloaded model.
 */
import { createApp, nextTick } from "vue";
import { createPinia } from "pinia";
import ToolsApp, { page } from "./ToolsApp.vue";
import { toolChat } from "./toolChat";
import "~/assets/reset.css";
import "~/assets/tailwind.css";
import "~/assets/variables.scss";
import { createWebI18n, native, useLocale } from "./common";

export const TOOLS = {
  "message-counter": () => import("~/pages/tools/message-counter.vue"),
  "word-counter": () => import("~/pages/tools/word-counter.vue"),
  "chat-heatmap": () => import("~/pages/tools/chat-heatmap.vue"),
  inactivity: () => import("~/pages/tools/inactivity.vue"),
  "losing-interest": () => import("~/pages/tools/losing-interest.vue"),
  "always-texting-first": () => import("~/pages/tools/always-texting-first.vue"),
} as const;

export interface ShowRequest {
  tool: keyof typeof TOOLS;
  text: string;
  locale: string;
}

const i18n = createWebI18n();
createApp(ToolsApp).use(createPinia()).use(i18n).mount("#app");

/** Resolves once the tool's results section is in the page. */
function resultsShown(timeoutMs = 30_000): Promise<void> {
  return new Promise((resolve, reject) => {
    const found = () => document.querySelector(".tools-page .landing-section");
    if (found()) return resolve();
    const observer = new MutationObserver(() => {
      if (!found()) return;
      observer.disconnect();
      clearTimeout(timer);
      resolve();
    });
    const timer = setTimeout(() => {
      observer.disconnect();
      reject(new Error("The tool showed no results"));
    }, timeoutMs);
    observer.observe(document.body, { childList: true, subtree: true });
  });
}

(window as any).WhatsAnalyzeTools = {
  async show(request: ShowRequest): Promise<boolean> {
    const load = TOOLS[request.tool];
    if (!load) throw new Error(`Unknown tool ${request.tool}`);
    useLocale(i18n, request.locale);
    toolChat.text = request.text;
    page.value = (await load()).default;
    await resultsShown();
    await nextTick();
    requestAnimationFrame(() => requestAnimationFrame(() => native("rendered")));
    return true;
  },
};
native("ready");
