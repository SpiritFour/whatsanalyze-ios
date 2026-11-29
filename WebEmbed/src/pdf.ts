/**
 * The iOS app's entry into the web app's PDF pipeline (utils/pdf/), so the
 * app prints exactly the document whatsanalyze.com prints. Nothing here
 * changes how the web code works; it only does what ChatPdfTool.vue does
 * around it: parse the export, label the document, apply the access rules.
 *
 * Native calls `window.WhatsAnalyzePDF.render(request)` and gets the PDF back
 * as base64. Progress goes to `webkit.messageHandlers.progress` when present.
 */
import { Chat } from "~/utils/transformChatData";
import { renderChatViewPdf } from "~/utils/pdf/chatPdf";
import { chatPdfLabels } from "~/utils/pdf/chatLabels";
import { designForAccess } from "~/utils/pdf/chatDesign";
import { DEFAULT_CHAT_VIEW_OPTIONS, normalizeChatViewOptions } from "~/utils/pdf/chatStyles";
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { filterChatMessages } from "~/utils/pdf/chatView";
import { ONE_TIME_PRICE, formatPrice } from "~/utils/pricing";
import { createWebI18n, parseChatText, useLocale } from "./common";

export interface RenderRequest {
  /** The export's text (_chat.txt). */
  text: string;
  title: string;
  locale: string;
  /** Any of ChatViewOptions; the rest are the web's defaults. */
  options?: Partial<ChatViewOptions>;
  /** Pro or a purchase for this chat: whole chat, Pro design. */
  fullAccess: boolean;
}

// In the app's web view the PDF is written on the page: a module worker
// served from the app's private URL scheme is not something every WebKit
// version loads, and the page is hidden anyway. builder.ts falls back to the
// page by itself when there is no Worker.
if ((window as any).webkit?.messageHandlers) {
  (window as any).Worker = undefined;
}

const i18n = createWebI18n();

function progress(percent: number) {
  (window as any).webkit?.messageHandlers?.progress?.postMessage(Math.round(percent));
}

async function blobToBase64(blob: Blob): Promise<string> {
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

async function renderBlob(request: RenderRequest): Promise<Blob> {
  const locale = useLocale(i18n, request.locale);
  const t = (key: string, values?: Record<string, unknown>) => i18n.global.t(key, values ?? {});

  const chat = new Chat(await parseChatText(request.text));
  const participants = Object.keys(chat.personColorMap || {});
  // As ChatPdfTool.vue: the most active person on the right, unless chosen.
  const me =
    request.options?.me && participants.includes(request.options.me)
      ? request.options.me
      : chat.messagesPerPerson?.[0]?.name || participants[0] || "";
  const requested = normalizeChatViewOptions(
    { ...DEFAULT_CHAT_VIEW_OPTIONS, ...(request.options ?? {}), me },
    me,
  );
  // As ChatPdfTool.vue: Pro parts only with full access.
  const options = designForAccess(requested, request.fullAccess);
  const filtered = filterChatMessages(chat.chatObject, options, participants);
  const context = {
    t,
    locale,
    link: (path: string) => ({ url: `https://whatsanalyze.com${path}`, text: `whatsanalyze.com${path}` }),
    price: formatPrice(ONE_TIME_PRICE, locale),
  };
  const facts = { participants, title: request.title, messages: filtered };

  return renderChatViewPdf({
    chat,
    attachments: [],
    options,
    title: request.title,
    labels: (printed: number, total: number) => ({
      ...chatPdfLabels(context, facts, options, printed, total),
      // The web's last page of a preview sells the PDF on the website; an iOS
      // app may not point to outside purchases, so the app leaves it out.
      outro: null,
    }),
    locale,
    isSample: !request.fullAccess,
    onProgress: progress,
  });
}

const api = {
  /** Resolves to the PDF as base64. */
  async render(request: RenderRequest): Promise<string> {
    return blobToBase64(await renderBlob(request));
  },
  /** For testing in a browser. */
  renderBlob,
};

(window as any).WhatsAnalyzePDF = api;
(window as any).webkit?.messageHandlers?.ready?.postMessage(true);
