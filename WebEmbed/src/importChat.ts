/**
 * Exports of the other messengers the site opens (Telegram, Signal,
 * Instagram, Messenger, LINE, KakaoTalk), read by its own importer and
 * written down as a WhatsApp export, which is what the app keeps and all its
 * pages read. Only the messages: WhatsApp's own exports, with their media,
 * the app reads itself (ChatKit).
 */
import { watch } from "vue";
import { parseChatFile } from "~/composables/useChatTool";
import { chatChooser } from "~/composables/useChatChooser";

export interface ImportRequest {
  /** Where the app serves the file (BundleSchemeHandler, `/import/`). */
  url: string;
  name: string;
  /** The chat to take, of an export with several. */
  pick?: string | null;
}
export type ImportResult =
  | { text: string; title: string | null; messenger: string | null }
  | { chats: { id: string; title: string; messages: number }[] };

const two = (n: number) => String(n).padStart(2, "0");

/** One line per message, as WhatsApp on an iPhone writes them. */
export function asWhatsApp(messages: { date: Date; author: string | null; message: string; attachment?: { fileName?: string } }[]) {
  return messages
    .filter((m) => m.author && (m.message || m.attachment?.fileName))
    .map((m) => {
      const d = new Date(m.date);
      const at = `${two(d.getDate())}/${two(d.getMonth() + 1)}/${d.getFullYear()}, ${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}`;
      // ": " ends the name, so it can't be in it.
      const author = m.author!.replace(/\s+/g, " ").replace(/: /g, " ").trim();
      return `[${at}] ${author}: ${m.message || `<attached: ${m.attachment!.fileName}>`}`;
    })
    .join("\n");
}

export async function importChat(request: ImportRequest): Promise<ImportResult> {
  const file = new File([await (await fetch(request.url)).blob()], request.name);
  let chats: Extract<ImportResult, { chats: unknown }>["chats"] | null = null;
  // The site asks in a dialog; the app in a sheet of its own.
  const stop = watch(
    // Set last by chooseChat: from then on it can be answered.
    () => chatChooser.resolve,
    (answer) => {
      const offered = chatChooser.chats;
      if (!answer || !offered) return;
      const picked = offered.find((chat) => chat.id === request.pick) ?? null;
      if (!picked) {
        chats = offered.map((chat) => ({
          id: chat.id,
          title: chat.title,
          messages: chat.messageCount ?? chat.messages.length,
        }));
      }
      answer(picked);
    },
    { flush: "sync" },
  );
  try {
    const { messages, messenger, sourceName } = await parseChatFile(file);
    return { text: asWhatsApp(messages as any), title: sourceName ?? null, messenger: messenger ?? null };
  } catch (error) {
    if (chats) return { chats };
    throw error;
  } finally {
    stop();
  }
}
