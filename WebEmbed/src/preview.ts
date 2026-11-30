/**
 * The PDF tool's live preview, as on the website (ChatPdfTool.vue's
 * ChatPreview): the free sample's messages in the chosen look. Native calls
 * `window.WhatsAnalyzePreview.show({ text, title, locale })` once per chat and
 * `update({ options, fullAccess })` whenever a choice changes; `rendered`
 * follows each.
 *
 * As on the website, the preview shows the whole design chosen, Pro parts
 * too; what the PDF carries is decided when it is made.
 */
import { createApp, markRaw, nextTick } from "vue";
import { anyEmoji } from "~/utils/pdf/builder";
import { CHAT_SAMPLE_COUNT } from "~/utils/pdf/chatPdf";
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { chatViewCss, chatViewHtml, prepareChatMessages } from "~/utils/pdf/chatView";
import { loadEmojiSprite } from "~/utils/pdf/emoji";
import PreviewApp, { css, html, label } from "./PreviewApp.vue";
import { createWebI18n, native, useLocale } from "./common";
import { filtered, pdfChat, pdfLabels, pdfOptions, type PdfChat, type WebMedia } from "./pdfChat";

const i18n = createWebI18n();
createApp(PreviewApp).use(i18n).mount("#app");
const t = (key: string, values?: Record<string, unknown>) => i18n.global.t(key, values ?? {});

let source: PdfChat | null = null;
let title = "";
let locale = "en";
let sprite = new Map<string, string>();
let latest = 0;

async function draw(chosen: Partial<ChatViewOptions> | undefined, fullAccess: boolean) {
  if (!source) return;
  const run = ++latest;
  const { design, printable } = pdfOptions(source, chosen, fullAccess);
  const messages = filtered(source, design);
  const prepared = await prepareChatMessages(messages.slice(0, CHAT_SAMPLE_COUNT), source.attachments, source.participants, {
    showMedia: design.showMedia,
  });
  if (run !== latest) return; // a newer choice is on its way
  html.value = chatViewHtml(
    {
      title,
      // What may be printed: the Pro cover only with full access.
      labels: pdfLabels(t, locale, title, source, messages, printable)(prepared.length, messages.length),
      messages: prepared,
      colors: source.chat.personColorMap || {},
      locale,
      avatars: {},
    },
    design,
    sprite,
  );
  css.value = chatViewCss(design, "screen");
  await nextTick();
  requestAnimationFrame(() => native("rendered"));
}

(window as any).WhatsAnalyzePreview = {
  async show(request: { text: string; title: string; locale: string; media?: WebMedia | null }): Promise<boolean> {
    locale = useLocale(i18n, request.locale);
    label.value = t("pdfTool.previewRegion");
    title = request.title;
    source = markRaw(await pdfChat(request.text, request.media));
    // Emoji as the PDF draws them, only for a chat that has emoji.
    const texts = [...source.chat.chatObject.map((m: any) => m.message), ...source.participants];
    if (anyEmoji(texts)) sprite = await loadEmojiSprite();
    return true;
  },
  async update(request: { options?: Partial<ChatViewOptions>; fullAccess: boolean }): Promise<boolean> {
    await draw(request.options, request.fullAccess);
    return true;
  },
};
native("ready");
