/**
 * What every entry page does the same way the site does: the site's messages
 * merged as i18n/i18n.config.js merges them, and the export parsed as
 * composables/useChatTool.ts parseChatText parses it.
 */
import { createI18n } from "vue-i18n";
import { parseString } from "whatsapp-chat-parser";
import { markSystemMessages } from "~/utils/systemMessages";
import { messages } from "~/utils/translations.js";
import { wrappedMessages } from "~/utils/wrapped/translations.js";

export function createWebI18n() {
  return createI18n({
    legacy: false,
    locale: "en",
    fallbackLocale: "en",
    warnHtmlMessage: false,
    missingWarn: false,
    fallbackWarn: false,
    messages: Object.fromEntries(
      Object.entries(messages).map(([locale, localeMessages]) => [
        locale,
        { ...(localeMessages as object), ...((wrappedMessages as any)[locale] || (wrappedMessages as any).en) },
      ]),
    ) as any,
  });
}

/** Switches to the app's language when the site has it, else English. */
export function useLocale(i18n: ReturnType<typeof createWebI18n>, requested: string): string {
  const locale = (i18n.global.availableLocales as string[]).includes(requested) ? requested : "en";
  i18n.global.locale.value = locale as any;
  document.documentElement.lang = locale;
  return locale;
}

export async function parseChatText(text: string) {
  const parsed = (await parseString(text, { parseAttachments: true })) as any[];
  markSystemMessages(parsed);
  return parsed.map((message, index) => ({
    ...message,
    author: typeof message.author === "string" ? message.author.trim() : message.author,
    absolute_id: index,
  }));
}

export const native = (name: string, body: unknown = true) =>
  (window as any).webkit?.messageHandlers?.[name]?.postMessage(body);
