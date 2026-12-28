/**
 * Stands in for the Firebase SDK (`firebase/app`, `firebase/functions`,
 * `firebase/firestore/lite`): the web views are offline, so the site's calls
 * go to the app (`cloud`, which replies; App/Core/Cloud/CloudAI.swift). It
 * adds who is asking (App Store Pro or Pro from the website), so the proof
 * never reaches the web view, and calls the same Cloud Functions. Errors come
 * back as the function's code ("not_subscribed", "daily_limit", …) or
 * "offline".
 */
async function callApp(name: string, data: unknown): Promise<any> {
  const cloud = (window as any).webkit?.messageHandlers?.cloud;
  if (!cloud) throw new Error("analysis_failed");
  try {
    // Through JSON: the bridge turns `undefined` into null, which isn't the same.
    return await cloud.postMessage({ name, data: JSON.parse(JSON.stringify(data)) });
  } catch (error: any) {
    throw new Error(String(error?.message ?? error ?? "analysis_failed"));
  }
}

export const getApp = () => null;

export function httpsCallable(_functions: unknown, name: string, _options?: unknown) {
  // The site's login is a stand-in here (shims/subscription.ts): never sent.
  const run = (data: any) => {
    const { email: _email, subscriptionId: _id, ...request } = data ?? {};
    return callApp(name, request);
  };
  const callable = async (data: unknown) => ({ data: await run(data) });
  // A streamed answer (the share picture) comes in one piece: the stream
  // ends with it, as utils/ai/cloudModel.ts expects.
  callable.stream = async (data: unknown) => {
    const result = run(data);
    return {
      data: result,
      stream: (async function* () {
        await result;
      })(),
    };
  };
  return callable;
}

/** Share links: one encrypted document, whose key only the link holds. */
export const getFirestore = () => null;
export const doc = (_db: unknown, collection: string, id: string) => ({ collection, id });
export const setDoc = (ref: { id: string }, value: { data: string }) =>
  callApp("storeShare", { id: ref.id, data: value.data });
export const getDoc = async (): Promise<never> => {
  throw new Error("The app opens no share links");
};
