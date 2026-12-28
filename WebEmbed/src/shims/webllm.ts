/**
 * Stands in for @mlc-ai/web-llm, which the site downloads a model with. The
 * app runs Apple's on-device model instead (src/ai.ts replaces the worker
 * utils/ai/llm.worker.ts would run in), so this is never used.
 */
export class MLCEngine {
  constructor(_options?: unknown) {}
  reload(): Promise<void> {
    return Promise.reject(new Error("WebLLM is not part of the app"));
  }
  chat = { completions: { create: () => Promise.reject(new Error("WebLLM is not part of the app")) } };
}
export const modelLibURLPrefix = "";
export const prebuiltAppConfig = { model_list: [] };
export const deleteModelInCache = () => Promise.resolve();
