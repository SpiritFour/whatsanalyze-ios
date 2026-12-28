/**
 * The PDF tool's live preview, as on the website (ChatPdfTool.vue's
 * ChatPreview): the free sample's messages in the chosen look. Native calls
 * `window.WhatsAnalyzePreview.show({ text, title, locale })` once per chat and
 * `update({ options, fullAccess, images, view })` whenever a choice changes;
 * `rendered` follows each.
 *
 * As on the website, the preview shows the whole design chosen, Pro parts
 * too; what the PDF carries is decided when it is made.
 */
import { createApp, markRaw, nextTick } from "vue";
import { anyEmoji } from "~/utils/pdf/builder";
import logo from "~/assets/whatsanalyze-logo-green-PWA.png";
import { CHAT_SAMPLE_COUNT, chatGeometry } from "~/utils/pdf/chatPdf";
import { chatCoverHtml, chatPagesCss, coverColor } from "~/utils/pdf/chatPages";
import { contentHeightPx, pageWidthPx, px } from "~/utils/pdf/page";
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { chatViewCss, chatViewHtml, coverFacesHtml, prepareChatMessages } from "~/utils/pdf/chatView";
import { loadEmojiSprite } from "~/utils/pdf/emoji";
import PreviewApp, { background, cover, css, html, label } from "./PreviewApp.vue";
import { createWebI18n, native, useLocale } from "./common";
import { designAssets, type PdfImages } from "./pdfImages";
import { filtered, pdfChat, pdfLabels, pdfOptions, type PdfChat, type WebMedia } from "./pdfChat";

const i18n = createWebI18n();
createApp(PreviewApp).use(i18n).mount("#app");
const t = (key: string, values?: Record<string, unknown>) => i18n.global.t(key, values ?? {});

let source: PdfChat | null = null;
let title = "";
let locale = "en";
let sprite = new Map<string, string>();
let latest = 0;

async function draw(chosen: Partial<ChatViewOptions> | undefined, fullAccess: boolean, images?: PdfImages, view = "chat") {
  if (!source) return;
  const run = ++latest;
  const { design, printable } = pdfOptions(source, chosen, fullAccess);
  const messages = filtered(source, design);
  const assets = await designAssets(design, images);
  if (view === "cover") {
    const total = messages.length;
    const printed = fullAccess ? total : Math.min(total, CHAT_SAMPLE_COUNT);
    const geometry = chatGeometry(design.paper);
    // The full design: this is where it is tried out, as on the website.
    const content = pdfLabels(t, locale, title, source, messages, design)(printed, total).cover;
    if (run !== latest) return;
    cover.value = {
      html: chatCoverHtml(
        content,
        logo,
        assets.coverPhoto,
        sprite,
        coverFacesHtml(source.participants, { colors: source.chat.personColorMap || {}, avatars: assets.avatars }, design, sprite),
      ),
      css: chatPagesCss(design, contentHeightPx(geometry)),
      background: coverColor(design),
      pageWidth: pageWidthPx(geometry),
      pageHeight: px(geometry.heightMm),
      margin: px(geometry.margin.left),
    };
    await nextTick();
    requestAnimationFrame(() => native("rendered"));
    return;
  }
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
      avatars: assets.avatars,
    },
    design,
    sprite,
  );
  css.value = chatViewCss(design, "screen");
  background.value = assets.wallpaper ?? "";
  cover.value = null;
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
  async update(request: {
    options?: Partial<ChatViewOptions>;
    fullAccess: boolean;
    images?: PdfImages;
    /** "chat" (default) or "cover". */
    view?: string;
  }): Promise<boolean> {
    await draw(request.options, request.fullAccess, request.images, request.view);
    return true;
  },
};
native("ready");
