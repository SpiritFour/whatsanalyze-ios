// The web's Tailwind config (web/tailwind.config.mjs, verbatim), pointed at
// the copied sources and the app's own entry files.
import web from "./web/tailwind.config.mjs";

export default {
  ...web,
  content: ["./web/components/wrapped/**/*.{js,vue,ts}", "./web/assets/**/*.{css,scss}", "./src/**/*.{vue,ts}"],
};
