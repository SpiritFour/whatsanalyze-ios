/**
 * The chat the tool page shows, set by tools.ts before the page is mounted,
 * and whether the page has been handed it yet (the landing sections in
 * shims/landing.ts tell the tool's results from the page's marketing by it).
 */
import { ref } from "vue";

export const toolChat = {
  text: "",
  /** The built-in sample chat, which has premade AI readings. */
  sample: false,
  /** Which participant the reader is, once they said. */
  me: null as string | null,
  /** The page's hero holds the tool itself ("What should I reply?"): shown. */
  showHero: false,
};
export const analyzed = ref(false);
