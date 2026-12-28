/**
 * What the app tells the AI pages, for the stand-ins of the website's stores
 * (shims/subscription.ts, shims/localModel.ts).
 */
import { ref } from "vue";

/** Pro in the app: App Store Pro, or Pro from the website. */
export const appPro = ref(false);
/** Whether Apple's on-device model can run: "available", or why not. */
export const appOnDevice = ref("available");
