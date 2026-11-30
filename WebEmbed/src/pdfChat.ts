/**
 * What ChatPdfTool.vue works out around the PDF code, for the app's PDF
 * (pdf.ts) and its live preview (preview.ts) alike: the chat, the options
 * with the side the app's user is on, the design as it may print, and the
 * labels printed on it.
 */
import { Chat } from "~/utils/transformChatData";
import { chatPdfLabels } from "~/utils/pdf/chatLabels";
import { designForAccess } from "~/utils/pdf/chatDesign";
import { DEFAULT_CHAT_VIEW_OPTIONS, normalizeChatViewOptions } from "~/utils/pdf/chatStyles";
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { filterChatMessages } from "~/utils/pdf/chatView";
import { ONE_TIME_PRICE, formatPrice } from "~/utils/pricing";
import { parseChatText } from "./common";

export interface PdfChat {
  chat: any;
  participants: string[];
}

export async function pdfChat(text: string): Promise<PdfChat> {
  const chat = new Chat(await parseChatText(text));
  return { chat, participants: Object.keys(chat.personColorMap || {}) };
}

/**
 * The options as chosen (`design`, what the preview shows) and as they may
 * print (`printable`: Pro parts only with full access), as ChatPdfTool.vue.
 */
export function pdfOptions({ chat, participants }: PdfChat, chosen: Partial<ChatViewOptions> | undefined, fullAccess: boolean) {
  // The most active person on the right, unless chosen.
  const me =
    chosen?.me && participants.includes(chosen.me)
      ? chosen.me
      : chat.messagesPerPerson?.[0]?.name || participants[0] || "";
  const design = normalizeChatViewOptions({ ...DEFAULT_CHAT_VIEW_OPTIONS, ...(chosen ?? {}), me }, me);
  const printable = designForAccess(design, fullAccess);
  return { design, printable };
}

export function filtered({ chat, participants }: PdfChat, options: ChatViewOptions) {
  return filterChatMessages(chat.chatObject, options, participants);
}

/** The printed labels, as ChatPdfTool.vue's labels(); no outro page (see pdf.ts). */
export function pdfLabels(
  t: (key: string, values?: Record<string, unknown>) => string,
  locale: string,
  title: string,
  { participants }: PdfChat,
  messages: unknown[],
  options: ChatViewOptions,
) {
  const context = {
    t,
    locale,
    link: (path: string) => ({ url: `https://whatsanalyze.com${path}`, text: `whatsanalyze.com${path}` }),
    price: formatPrice(ONE_TIME_PRICE, locale),
  };
  const facts = { participants, title, messages };
  return (printed: number, total: number) => ({
    ...chatPdfLabels(context, facts, options, printed, total),
    // The web's last page of a preview sells the PDF on the website; an iOS
    // app may not point to outside purchases, so the app leaves it out.
    outro: null,
  });
}
