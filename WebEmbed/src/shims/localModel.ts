/**
 * The site's on-device model module (utils/ai/localModel.ts), with Apple's
 * model for the one the site downloads: nothing to download, and whether it
 * can run is the app's to say (`onDevice`, ai.ts). Its requests go to the
 * app through the Worker stand-in in ai.ts.
 */
import { appOnDevice } from "../aiState";
import { LOCAL_MODELS, type LocalModel } from "../../web/utils/ai/localModel";

export * from "../../web/utils/ai/localModel";

const APPLE: LocalModel = { ...LOCAL_MODELS.mobile(true), id: "apple-on-device", downloadMb: 0 };

export const checkLocalModel = async () => ({
  model: APPLE,
  unavailable: appOnDevice.value === "available" ? null : ("no_adapter" as const),
});
export const isModelDownloaded = async () => true;
export const keepModelCached = () => {};
export const meteredConnection = () => null;
export const takeCrashedRun = () => null;
export const smallerModel = () => null;
export const reportLocalFailure = async () => {};
