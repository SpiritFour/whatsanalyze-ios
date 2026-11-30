/**
 * Vuetify's <v-icon>, which the site's tool pages use for Material Design
 * Icons ("mdi-timer-sand"), without Vuetify: the icon's path from @mdi/js as
 * an inline SVG, sized and coloured as Vuetify does. The icons are the ones
 * the copied web files name (virtual:mdi-icons, made by vite.config.js).
 */
import { defineComponent, h } from "vue";
import icons from "virtual:mdi-icons";

export default defineComponent({
  name: "VIcon",
  props: {
    color: { type: String, default: "" },
    size: { type: [String, Number], default: 24 },
    icon: { type: String, default: "" },
  },
  setup(props, { slots }) {
    return () => {
      const text = (slots.default?.() ?? [])
        .map((node) => (typeof node.children === "string" ? node.children : ""))
        .join("")
        .trim();
      const name = props.icon || text;
      const path = (icons as Record<string, string>)[name];
      if (!path) console.warn(`v-icon: no icon "${name}"`);
      const size = typeof props.size === "number" || /^\d+$/.test(String(props.size)) ? `${props.size}px` : props.size;
      return h(
        "span",
        {
          class: "v-icon",
          "aria-hidden": "true",
          style: {
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            width: size,
            height: size,
            color: props.color || undefined,
            verticalAlign: "middle",
          },
        },
        path ? [h("svg", { viewBox: "0 0 24 24", width: "100%", height: "100%" }, [h("path", { d: path, fill: "currentColor" })])] : [],
      );
    };
  },
});
