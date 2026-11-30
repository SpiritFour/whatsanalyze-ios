/** Replaces ~/utils/ai/report: the app has no AI reports (website only). */
export type AiReport = Record<string, unknown>;
export const isAiReport = (_value: unknown): _value is AiReport => false;
