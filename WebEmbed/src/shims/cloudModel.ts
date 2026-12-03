/**
 * The website's utils/ai/cloudModel.ts for the app: the same functions, but
 * each call goes to the app (`cloud`, which replies; App/Core/Cloud/CloudAI.swift)
 * instead of to Firebase from the web view. The app adds who is asking (App
 * Store Pro or Pro from the website) and sends it to the same Cloud
 * Functions, so the Pro proof never reaches the web view. The `credentials`
 * the web code passes are ignored: the app knows better.
 *
 * Like on the website, only the digest (anonymized on the device by
 * utils/ai/digest.js) is sent, never the chat. Errors come back as the
 * function's code ("not_subscribed", "daily_limit", "preview_used", …), or
 * "offline".
 */
import type {
  AiAsk,
  AiLanguage,
  ChatDigest,
  ChatInsights,
  CoachKind,
  CoachTurn,
} from "~/functions/src/ai/insights";
import type { PreviewLocked } from "~/functions/src/ai/preview";

export interface CloudAllowance {
  remaining: number;
  limit: number;
}

async function callApp<T>(name: string, data: unknown): Promise<T> {
  const cloud = (window as any).webkit?.messageHandlers?.cloud;
  if (!cloud) throw new Error("analysis_failed");
  try {
    return (await cloud.postMessage({ name, data })) as T;
  } catch (error: any) {
    throw new Error(String(error?.message ?? error ?? "analysis_failed"));
  }
}

export async function analyzeInCloud(
  _functions: unknown,
  _credentials: unknown,
  digest: ChatDigest,
  language: AiLanguage,
  ask?: AiAsk,
): Promise<{
  insights: ChatInsights;
  allowance: CloudAllowance | null;
  locked: PreviewLocked | null;
}> {
  const data = await callApp<{
    insights: ChatInsights;
    remaining?: number;
    limit?: number;
    locked?: PreviewLocked;
  }>("analyzeChatAi", { digest, language, ask: ask ?? null });
  return {
    insights: data.insights,
    allowance: data.locked ? null : { remaining: data.remaining!, limit: data.limit! },
    locked: data.locked ?? null,
  };
}

export async function coachInCloud(
  _functions: unknown,
  _credentials: unknown,
  request: {
    digest: ChatDigest;
    language: AiLanguage;
    kind: CoachKind;
    history: CoachTurn[];
    me?: string;
    context?: string;
    background?: string;
  },
): Promise<{ reply: string; allowance: CloudAllowance; free: boolean }> {
  const data = await callApp<{ reply: string; remaining: number; limit: number; free?: boolean }>(
    "coachChatAi",
    request,
  );
  return {
    reply: data.reply,
    allowance: { remaining: data.remaining, limit: data.limit },
    free: !!data.free,
  };
}

export async function getCloudAllowance(): Promise<CloudAllowance> {
  return callApp<CloudAllowance>("getAiAllowance", {});
}
