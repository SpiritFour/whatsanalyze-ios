/**
 * The iOS app's entry into the web app's PDF pipeline (utils/pdf/), so the
 * app prints exactly the document whatsanalyze.com prints. Nothing here
 * changes how the web code works; it only does what ChatPdfTool.vue does
 * around it: parse the export, label the document, apply the access rules.
 *
 * Native calls `window.WhatsAnalyzePDF.render(request)` and gets the PDF back
 * as base64. Progress goes to `webkit.messageHandlers.progress` when present.
 *
 * The analysis pages show the analysis page's own cards as pictures, as on the
 * website: components/pdf/AnalyticsCapture.vue draws them off screen on this
 * page. The pictures are taken here, one card at a time (see captureCards).
 */
import { createApp, markRaw } from "vue";
import { createPinia } from "pinia";
import { Chart as ChartJS } from "chart.js";
import html2canvas from "html2canvas";
import AnalyticsCapture from "~/components/pdf/AnalyticsCapture.vue";
import { Chat } from "~/utils/transformChatData";
import { renderChatViewPdf } from "~/utils/pdf/chatPdf";
import { renderCourtPdf } from "~/utils/pdf/court";
import { parseChatFile } from "~/composables/useChatTool";
import { chatPdfLabels } from "~/utils/pdf/chatLabels";
import { designForAccess, resolveStyle } from "~/utils/pdf/chatDesign";
import { DEFAULT_CHAT_VIEW_OPTIONS, normalizeChatViewOptions } from "~/utils/pdf/chatStyles";
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { filterChatMessages } from "~/utils/pdf/chatView";
import { ONE_TIME_PRICE, formatPrice } from "~/utils/pricing";
import "~/assets/tailwind.css";
import "~/assets/variables.scss";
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

// The card renderer, mounted once; its cards only exist while capturing.
const captureRoot = document.createElement("div");
document.body.appendChild(captureRoot);
const capturer = createApp(AnalyticsCapture).use(createPinia()).use(i18n).mount(captureRoot) as unknown as {
  warm(chat: unknown): void;
};

const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/** As AnalyticsCapture.vue: 2× on its 1000 px layout, JPEG at 0.85. */
const SCALE = 2;
const QUALITY = 0.85;

interface CardImage {
  dataUrl: string;
  width: number;
  height: number;
}

/** AnalyticsCapture.vue's cardsIn: every card and row, in page order. */
function cardsIn(page: Element): Element[] {
  const cards: Element[] = [];
  const expand = (element: Element) => {
    for (const child of Array.from(element.children)) {
      if (getComputedStyle(child).display === "contents") expand(child);
      else cards.push(child);
    }
  };
  for (const element of Array.from(page.querySelectorAll("[data-pdf-card], [data-pdf-split]"))) {
    if (element.hasAttribute("data-pdf-split")) expand(element);
    else cards.push(element);
  }
  return cards;
}

/**
 * The drawn cards as pictures, one card at a time. AnalyticsCapture.vue's
 * own capture takes one picture of all cards and cuts it up: about
 * 2000 × 9500 px, more than the 4096 × 4096 a canvas may have in iOS WebKit,
 * so on an iPhone it fails. One card at a time stays far below that.
 */
async function captureCards(background: string): Promise<CardImage[]> {
  const page = document.querySelector(".pdf-capture__page");
  if (!page) return [];
  const images: CardImage[] = [];
  for (const card of cardsIn(page)) {
    const box = card.getBoundingClientRect();
    // A card with nothing in it (no highlights for a tiny chat) takes no slot.
    if (!box.width || !box.height) continue;
    const canvas = await html2canvas(card as HTMLElement, {
      scale: SCALE,
      logging: false,
      useCORS: true,
      backgroundColor: background,
      // Only the card and the styles: the copy html2canvas makes stays small.
      ignoreElements: (node) =>
        !(node.contains(card) || card.contains(node) || node.ownerDocument.head.contains(node)),
    });
    images.push({ dataUrl: canvas.toDataURL("image/jpeg", QUALITY), width: box.width, height: box.height });
    canvas.width = canvas.height = 0;
  }
  return images;
}

/**
 * The analysis cards as pictures, of the messages the PDF is about (as
 * ChatPdfTool.vue's captureAnalytics). Chart.js animates the charts in with
 * requestAnimationFrame, which a web view out of sight may run slowly, so
 * they are finished at once before the pictures are taken. An empty list
 * makes the PDF draw its own analysis pages, as on the website.
 */
async function captureAnalytics(source: unknown, options: ChatViewOptions): Promise<CardImage[]> {
  if (options.analysis === false) return [];
  try {
    capturer.warm(source);
    // AnalyticsCapture's own settle time (nextTick + 900 ms).
    await wait(1000);
    for (const chart of Object.values(ChartJS.instances)) {
      chart.stop();
      chart.update("none");
    }
    return await captureCards(resolveStyle(options).page);
  } catch (error) {
    console.error("Could not capture the analysis for the PDF", error);
    return [];
  } finally {
    capturer.warm(null);
  }
}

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
  const analyticsSource = markRaw(options.hideSystem || options.from || options.to ? new Chat(filtered) : chat);
  const analytics = await captureAnalytics(analyticsSource, options);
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
    analytics,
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

export interface CourtRequest {
  /** The export's text (_chat.txt), as the app keeps it. */
  text: string;
  paper: "a4" | "letter";
  /** Pro or a purchase for this chat: the whole transcript. */
  fullAccess: boolean;
}

/**
 * The court transcript (court-evidence and proof-of-relationship pages on
 * the site: CourtPdfSection → PdfDownloadPopup → renderCourtPdf). The app
 * keeps only the chat's text, never its media, so the fingerprint is of the
 * export's _chat.txt (which a recipient checks in the .zip with
 * `shasum -a 256 _chat.txt`) and no attachments are hashed.
 */
async function renderCourtBlob(request: CourtRequest): Promise<Blob> {
  const file = new File([request.text], "_chat.txt", { type: "text/plain" });
  const { messages, source } = await parseChatFile(file);
  return renderCourtPdf({
    chat: new Chat(messages),
    attachments: [],
    isSample: !request.fullAccess,
    source,
    onProgress: progress,
    paper: request.paper,
  });
}

const api = {
  /** The court transcript, as base64. */
  async renderCourt(request: CourtRequest): Promise<string> {
    return blobToBase64(await renderCourtBlob(request));
  },
  renderCourtBlob,
  /** Resolves to the PDF as base64. */
  async render(request: RenderRequest): Promise<string> {
    return blobToBase64(await renderBlob(request));
  },
  /** For testing in a browser. */
  renderBlob,
};

(window as any).WhatsAnalyzePDF = api;
(window as any).webkit?.messageHandlers?.ready?.postMessage(true);
