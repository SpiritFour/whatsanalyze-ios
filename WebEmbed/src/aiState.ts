/**
 * What the AI page (AiApp.vue) and the stand-ins for the website's stores
 * (shims/subscription.ts, shims/library.ts) share.
 */
import { ref } from "vue";

/** Pro in the app: App Store Pro, or Pro from the website. Set by ai.ts. */
export const appPro = ref(false);

/** The coach conversation that goes with the reading shown. */
export const keptCoach = ref<{ summary: string; turns: unknown[] } | null>(null);
