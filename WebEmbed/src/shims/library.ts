/**
 * The website's saved-chats library (composables/useLibrary.ts), for the one
 * chat the page shows. What a chat keeps (its readings and what they found,
 * the coach conversations, who the reader is, the share pictures and
 * Wrapped's AI cards) is one JSON document the app stores with the chat: it
 * comes in with `openMemory` and goes back through `memory` on every change.
 */
import { computed, ref } from "vue";
import type { AiReport } from "~/utils/ai/report";
import { mergeKnown, withFactText, withoutFact } from "~/utils/library/known";
import { chatPeopleCounts } from "~/composables/useWhoAreYou";
import { native } from "../common";

export { useSavedChatLabels } from "../../web/composables/useLibrary";

export interface SavedReading {
  id: string;
  createdAt: number;
  report: AiReport;
  rated?: "up" | "down";
  builtOn?: string[];
}
export interface KnownFact {
  id: string;
  text: string;
  by: "reading" | "you";
  readingId: string | null;
  at: number;
}
export interface KeptPicture {
  image: string;
  caption: string | null;
  style: string;
}

interface Memory {
  me?: string | null;
  readings: SavedReading[];
  known: { facts: KnownFact[]; seen: string[] } | null;
  coach: Record<string, unknown[]>;
  pictures: Record<string, KeptPicture>;
  wrappedCards: Record<string, unknown>;
}
const empty = (): Memory => ({ readings: [], known: null, coach: {}, pictures: {}, wrappedCards: {} });

const ID = "chat";
const memory = ref<Memory>(empty());
let messages: any[] | null = null;
let title: string | null = null;
let participants: string[] = [];
/** The sample's readings are premade: nothing of it is kept. */
let keeps = false;

export function openMemory(json: string | null | undefined, chat: any[], name: string, sample = false) {
  let kept: Partial<Memory> = {};
  try {
    kept = JSON.parse(json || "{}") ?? {};
  } catch {
    // Unreadable: start without it.
  }
  title = name || null;
  participants = chatPeopleCounts(chat).map((person) => person.name);
  messages = chat;
  memory.value = { ...empty(), ...kept };
  keeps = !sample;
}

/** What the chat keeps, as it is now. */
export const memoryNow = () => memory.value;

/** The next page starts with the question form, not the newest reading. */
let fresh = false;
export const startFresh = () => {
  fresh = true;
};

const plain = <T>(value: T): T => JSON.parse(JSON.stringify(value));
const save = () => {
  if (keeps) native("memory", JSON.stringify(memory.value));
};

const chats = computed(() => [{ id: ID, title, participants, isGroup: participants.length > 2, me: memory.value.me ?? null }]);

const library = {
  ready: ref(true),
  chats,
  lastOpened: ref(null),
  chatById: (id: string | null) => (keeps && id === ID ? chats.value[0] : null),
  idFor: (_chat: unknown) => (keeps ? ID : null),
  savedIdFor: async (_chat: unknown) => (keeps ? ID : null),
  restoreActive: async () => (messages ? { messages } : null),

  setMe: async (_id: string, name: string | null) => {
    memory.value.me = name;
    save();
  },

  readings: async (_id: string) => {
    if (fresh) {
      fresh = false;
      return [];
    }
    return plain(memory.value.readings).sort((a, b) => b.createdAt - a.createdAt);
  },
  async addReading(_id: string, report: AiReport, builtOn: string[] = []) {
    const reading: SavedReading = {
      id: crypto.randomUUID(),
      createdAt: Date.now(),
      report: plain(report),
      ...(builtOn.length ? { builtOn } : {}),
    };
    memory.value.readings.push(reading);
    memory.value.known = mergeKnown(memory.value.known, memory.value.readings);
    save();
    return plain(reading);
  },
  rateReading: async (id: string, rating: "up" | "down") => {
    const reading = memory.value.readings.find((r) => r.id === id);
    if (reading) reading.rated = rating;
    save();
  },

  known: async (_id: string): Promise<KnownFact[]> => plain(memory.value.known?.facts ?? []),
  forgetFact: async (_id: string, fact: string) => {
    memory.value.known = withoutFact(memory.value.known, fact);
    save();
  },
  editFact: async (_id: string, fact: string, text: string) => {
    memory.value.known = withFactText(memory.value.known, fact, text);
    save();
  },

  coachTurns: async (_chat: unknown, summary: string) => plain(memory.value.coach[summary] ?? null),
  keepCoachTurns: async (_chat: unknown, summary: string, turns: unknown[]) => {
    memory.value.coach[summary] = plain(turns);
    save();
  },

  sharePicture: async (_chat: unknown, key: string) => plain(memory.value.pictures[key] ?? null),
  keepSharePicture: async (_chat: unknown, key: string, picture: KeptPicture) => {
    memory.value.pictures[key] = plain(picture);
    save();
  },
  wrappedCards: async (_chat: unknown, story: string) => plain(memory.value.wrappedCards[story] ?? null) as any,
  keepWrappedCards: async (_chat: unknown, story: string, cards: unknown) => {
    memory.value.wrappedCards[story] = plain(cards);
    save();
  },

  // The app keeps its own record of these (Telemetry, ChatLibrary).
  recordActivity: async () => {},
  setLastTool: async () => {},
  markWrapped: async () => {},
};
export const useLibrary = () => library;
