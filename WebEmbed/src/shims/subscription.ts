/**
 * The website's subscription store (stores/subscription.ts), as far as the
 * AI pages ask it: whether the reader has Pro. In the app that is App Store
 * Pro or Pro from the website. The email and subscription id only say that
 * there is one: the app sends the real proof itself (shims/firebase.ts).
 */
import { computed } from "vue";
import { defineStore } from "pinia";
import { appPro } from "../aiState";

export const useSubscriptionStore = defineStore("subscription", () => ({
  isSubscriptionValid: computed(() => appPro.value),
  getEmail: computed(() => (appPro.value ? "app" : null)),
  getSubscriptionId: computed(() => (appPro.value ? "app" : null)),
}));
