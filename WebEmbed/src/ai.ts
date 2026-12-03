/**
 * The iOS app's entry into the site's AI chat analysis, on the device. The
 * site runs a downloaded model (WebLLM) in a worker; the app answers the
 * same requests with Apple's on-device model: `Worker` is replaced here by
 * one that sends each request to the app (`llm`, which replies), so
 * utils/ai/localModel.ts — its prompts, its reading in parts, its checks —
 * runs as it does on the site.
 *
 * Native calls `window.WhatsAnalyzeAI.show({ text, locale, report?, ask? })`;
 * `ask` picks the question, as the site's `?ask=` does (a preset's id, or
 * `year` from Wrapped). `reset()` starts a new reading. The page posts
 * `report` (to keep it), `busy` and `failed`.
 */
import { createApp, markRaw } from "vue";
import { createPinia } from "pinia";
import AiApp, { askFromApp, chatMessages, resetToken, savedReport } from "./AiApp.vue";
import "~/assets/tailwind.css";
import "~/assets/variables.scss";
import { createWebI18n, native, parseChatText, useLocale } from "./common";

/** utils/ai/llm.worker.ts's messages, answered by the app's model. */
class AppleModel {
  onmessage: ((event: { data: unknown }) => void) | null = null;
  onerror: ((event: { message: string }) => void) | null = null;

  constructor(_url?: unknown, _options?: unknown) {}

  postMessage({ request }: { model: string; request: unknown }) {
    const llm = (window as any).webkit?.messageHandlers?.llm;
    if (!llm) {
      this.onmessage?.({ data: { type: "error", message: "No on-device model in this app" } });
      return;
    }
    Promise.resolve(llm.postMessage(request)).then(
      (reply: { content: string; finish?: string }) =>
        this.onmessage?.({ data: { type: "done", content: reply?.content ?? "", finish: reply?.finish } }),
      (error: unknown) =>
        this.onmessage?.({ data: { type: "error", message: String((error as any)?.message ?? error) } }),
    );
  }

  terminate() {
    native("stop");
  }
}
(window as any).Worker = AppleModel;

const i18n = createWebI18n();
createApp(AiApp).use(createPinia()).use(i18n).mount("#app");

let lastReset = 0;

(window as any).WhatsAnalyzeAI = {
  async show(request: { text: string; locale: string; report?: string | null; ask?: string | null }): Promise<boolean> {
    useLocale(i18n, request.locale);
    chatMessages.value = markRaw(await parseChatText(request.text));
    savedReport.value = request.report ? JSON.parse(request.report) : null;
    askFromApp.value = request.ask ?? null;
    return true;
  },
  reset() {
    resetToken.value++;
    return true;
  },
  /** The app's "New reading": `reset` counts up. */
  update(request: { reset?: number }) {
    if ((request.reset ?? 0) > lastReset) {
      lastReset = request.reset!;
      resetToken.value++;
    }
    return true;
  },
};
native("ready");
