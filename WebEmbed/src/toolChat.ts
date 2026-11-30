/**
 * The chat the tool page shows, set by tools.ts before the page is mounted,
 * and whether the page has been handed it yet (the landing sections in
 * shims/landing.ts tell the tool's results from the page's marketing by it).
 */
import { ref } from "vue";

export const toolChat = { text: "" };
export const analyzed = ref(false);
