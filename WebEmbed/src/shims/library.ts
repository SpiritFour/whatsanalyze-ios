/**
 * The website's saved-chats library (composables/useLibrary.ts), as far as
 * the AI coach uses it: the conversation that goes with a reading. The app
 * keeps it in the reading it saves with the chat (`coach` in the report
 * JSON, see AiApp.vue), so it is still there when the chat is opened again.
 */
import { keptCoach } from "../aiState";

export const useLibrary = () => ({
  async coachTurns(_chat: unknown, summary: string) {
    return keptCoach.value?.summary === summary ? keptCoach.value.turns : null;
  },
  async keepCoachTurns(_chat: unknown, summary: string, turns: unknown[]) {
    keptCoach.value = { summary, turns: JSON.parse(JSON.stringify(turns)) };
  },
});
