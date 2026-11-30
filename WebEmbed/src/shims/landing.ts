/**
 * The website's landing-page parts, in the app's tool pages. A tool page on
 * the site is a landing page: a hero with the upload box, the results once a
 * chat is in, and sections that explain and sell the tool. The app shows the
 * results only:
 *
 * - LandingSection: shown only if it appeared after the chat was handed over
 *   (the results); the sections on the page from the start (examples, FAQ,
 *   how it works) are not.
 * - LandingHero: only its slot, unseen, for the upload box stand-in in it.
 * - Cards, steps, FAQ, call to action, buttons, quotes and the library or AI
 *   offers: nothing.
 */
import { defineComponent, h } from "vue";
import RealLandingSection from "~/components/landing/LandingSection.vue";
import { analyzed } from "../toolChat";

export const LandingSection = defineComponent({
  name: "LandingSection",
  inheritAttrs: false,
  setup(_, { attrs, slots }) {
    const isResult = analyzed.value;
    return () => (isResult ? h(RealLandingSection, { ...attrs, reveal: false }, slots) : null);
  },
});

export const LandingHero = defineComponent({
  name: "LandingHero",
  setup(_, { slots }) {
    return () => h("div", { hidden: true }, slots.default?.());
  },
});

export const Nothing = defineComponent({
  name: "Nothing",
  setup() {
    return () => null;
  },
});
