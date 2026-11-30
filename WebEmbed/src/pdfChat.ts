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
import type { AttachmentSource } from "~/utils/attachments";
import { parseChatText } from "./common";

export interface PdfChat {
  /** The chat as the pages print it (media lines pointing at the kept files). */
  chat: any;
  /** The messages as exported, for the analysis pages. */
  messages: any[];
  participants: string[];
  /** The kept media, read from the app's disk when a page needs a file. */
  attachments: AttachmentSource[];
}

/** The media the app keeps with a chat (LoadedChat.webMedia in Swift). */
export interface WebMedia {
  /** Where the files are served: wa-embed://app/media/<chat id>/ */
  base: string;
  items: { name: string; kind: "photo" | "video" | "voice" | "other"; file: string; duration?: number }[];
}

export async function pdfChat(text: string, media?: WebMedia | null): Promise<PdfChat> {
  const messages = await parseChatText(text);
  const { printed, attachments } = withMedia(messages, media);
  const chat = new Chat(printed);
  return { chat, messages, participants: Object.keys(chat.personColorMap || {}), attachments };
}

/** As chatView.ts decides a message is only its attachment's line. */
const isAttachmentLine = (text: string, fileName: string) => {
  const trimmed = text.trim();
  return trimmed.includes(fileName) && trimmed.length <= fileName.length + 24;
};

/** "0:12", "1:02:05", as voice messages show their length. */
const clock = (seconds: number) => {
  const s = Math.max(0, Math.round(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const rest = String(s % 60).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${rest}` : `${m}:${rest}`;
};

/**
 * The kept files as the PDF code's attachments, each read only when a page
 * shows it, and the messages pointing at them. A photo kept in another
 * format (HEIC as JPEG) and a video (its poster frame, which the website's
 * PDF has no counterpart for) are printed as the kept picture: the video
 * with 🎬 and its length instead of its file name.
 */
function withMedia(messages: any[], media?: WebMedia | null) {
  if (!media?.items.length) return { printed: messages, attachments: [] as AttachmentSource[] };
  const byName = new Map(media.items.map((item) => [item.name, item]));
  const attachments: AttachmentSource[] = media.items.map((item) => ({
    name: item.file,
    zipEntry: {
      async: async () => new Uint8Array(await (await fetch(media.base + encodeURIComponent(item.file))).arrayBuffer()),
    } as any,
  }));
  const printed = messages.map((message) => {
    const name: string | undefined = message.attachment?.fileName;
    const item = name ? byName.get(name) : undefined;
    if (!item || item.file === item.name || item.kind === "voice") return message;
    const text: string = message.message || "";
    const onlyTheFile = isAttachmentLine(text, name!);
    const video = item.kind === "video" ? `🎬${item.duration ? ` ${clock(item.duration)}` : ""}` : "";
    return {
      ...message,
      attachment: { ...message.attachment, fileName: item.file },
      message: onlyTheFile ? video : [video, text].filter(Boolean).join(" "),
    };
  });
  return { printed, attachments };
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

/** The same, of the messages as exported (for the analysis pages). */
export function filteredExported({ messages, participants }: PdfChat, options: ChatViewOptions) {
  return filterChatMessages(messages, options, participants);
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
