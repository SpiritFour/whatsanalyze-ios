/**
 * The website's subscription store (stores/subscription.ts), as far as the
 * AI coach asks it: whether the reader has Pro. In the app that is App
 * Store Pro or Pro from the website (`pro` from the app, AiApp.vue); the
 * email and subscription id are the app's to send (shims/cloudModel.ts), so
 * these are stand-ins.
 */
import { appPro } from "../aiState";

export const useSubscriptionStore = () => ({
  get isSubscriptionValid() {
    return appPro.value;
  },
  getEmail: "app",
  getSubscriptionId: "app",
});
