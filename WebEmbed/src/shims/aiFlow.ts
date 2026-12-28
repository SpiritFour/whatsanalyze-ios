/**
 * The site opens the AI over its results (composables/useAiFlow.ts); the app
 * has a screen for it, which a link to the AI page opens (shims/nuxt.ts).
 */
import { ref } from "vue";

export const useAiFlow = () => ({
  ask: ref(null),
  to: (question: string) => `/tools/ai-chat-analyzer?ask=${question}`,
});
