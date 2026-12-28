/**
 * The iOS app's entry into the site's AI pages (AiApp.vue). The on-device
 * model the site downloads (WebLLM, in a worker) is Apple's here: `Worker`
 * is replaced by one that sends each request to the app (`llm`, which
 * replies), so utils/ai/localModel.ts, its prompts, its reading in parts and
 * its checks, runs as it does on the site.
 *
 * Native calls `window.WhatsAnalyzeAI.show({ text, title, locale, memory?, ask?,
 * tool?, pro, onDevice, sample? })`:
 * - `memory`: what the chat keeps (shims/library.ts), as `memory` posted it;
 * - `ask`: the question picked, as the site's `?ask=` does (a preset's id,
 *   or `year` from Wrapped);
 * - `tool`: the tool that opened it. "what-to-reply" is the site's own page,
 *   which works without a chat too (an empty `text`);
 * - `pro`: App Store Pro or Pro from the website;
 * - `onDevice`: "available", or why Apple's model can't run.
 * `update({ reset?, pro? })`: a new reading (`reset` counts up), or Pro
 * bought meanwhile.
 *
 * The cloud AI, share pictures and share links go to the app too (`cloud`,
 * shims/firebase.ts). The page posts `memory`, `busy`, `unlock` (the
 * paywall), `ai` (ask about this chat) and `close` (another chat).
 */
import { createApp, defineComponent, h, watch } from "vue";
import { createPinia } from "pinia";
import AiPage from "~/pages/tools/ai-chat-analyzer.vue";
import ReplyPage from "~/pages/tools/what-to-reply.vue";
import AiApp, { page, run } from "./AiApp.vue";
import { aiMessages } from "./aiMessages";
import { appOnDevice, appPro } from "./aiState";
import { analyzed, toolChat } from "./toolChat";
import { memoryNow, openMemory, startFresh } from "./shims/library";
import { route } from "./shims/nuxt";
import "~/assets/reset.css";
import "~/assets/tailwind.css";
import "~/assets/variables.scss";
import { bridgeShare, createWebI18n, native, parseChatText, useLocale } from "./common";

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

bridgeShare();
const i18n = createWebI18n();
// The app's own words, and the site's that speak of a browser or a download.
for (const [locale, messages] of Object.entries(aiMessages)) i18n.global.mergeLocaleMessage(locale, messages);
createApp(AiApp).use(createPinia()).use(i18n).mount("#app");

// Why the on-device reading can't run, in the page's one line for it.
watch(appOnDevice, (state) => {
  if (state === "available") return;
  for (const [locale, messages] of Object.entries(aiMessages)) {
    i18n.global.mergeLocaleMessage(locale, {
      toolsAi: { localUnsupportedDevice: messages.appAi[`local_${state}`] ?? messages.appAi.local_unavailable },
    });
  }
});

const ReadingPage = defineComponent({
  name: "ReadingPage",
  setup: () => () => h(AiPage as any, { onBusy: (busy: boolean) => native("busy", busy) }),
});

let lastReset = 0;

(window as any).WhatsAnalyzeAI = {
  async show(request: {
    text: string;
    title?: string;
    locale: string;
    memory?: string | null;
    ask?: string | null;
    tool?: string | null;
    pro?: boolean;
    onDevice?: string;
    sample?: boolean;
  }): Promise<boolean> {
    useLocale(i18n, request.locale);
    appPro.value = !!request.pro;
    appOnDevice.value = request.onDevice ?? "available";
    openMemory(request.memory, request.text ? await parseChatText(request.text) : [], request.title ?? "", request.sample);
    Object.assign(toolChat, { text: request.text, sample: !!request.sample, me: memoryNow().me ?? null });
    analyzed.value = false;

    const reply = request.tool === "what-to-reply";
    toolChat.showHero = reply;
    route.query = {};
    if (reply) {
      if (request.text) route.query = { mode: "chat" };
    } else if (request.ask) {
      // The newest reading that answered this question, else a new one.
      const kept = memoryNow().readings.filter((r) => r.report.asked?.preset === request.ask);
      if (kept.length) route.query = { reading: kept[kept.length - 1].id };
      else {
        route.query = { ask: request.ask };
        startFresh();
      }
    }
    page.value = reply ? ReplyPage : ReadingPage;
    run.value++;
    return true;
  },
  update(request: { reset?: number; pro?: boolean }) {
    // Pro bought or unlocked while the page is open.
    if (typeof request.pro === "boolean") appPro.value = request.pro;
    if ((request.reset ?? 0) > lastReset) {
      lastReset = request.reset!;
      route.query = {};
      startFresh();
      analyzed.value = false;
      toolChat.me = memoryNow().me ?? null;
      run.value++;
    }
    return true;
  },
};
native("ready");
