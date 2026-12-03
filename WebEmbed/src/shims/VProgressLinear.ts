/**
 * Vuetify's <v-progress-linear>, which the AI coach shows while it thinks,
 * without Vuetify: a thin bar in the colour given, sliding when
 * indeterminate.
 */
import { defineComponent, h } from "vue";

export default defineComponent({
  name: "VProgressLinear",
  props: {
    modelValue: { type: Number, default: 0 },
    indeterminate: { type: Boolean, default: false },
    color: { type: String, default: "#21a68d" },
    rounded: { type: Boolean, default: false },
  },
  setup(props) {
    return () =>
      h(
        "div",
        {
          class: "v-progress-linear",
          role: "progressbar",
          style: {
            position: "relative",
            height: "4px",
            overflow: "hidden",
            borderRadius: props.rounded ? "4px" : "0",
            background: `color-mix(in srgb, ${props.color} 18%, transparent)`,
          },
        },
        [
          h("div", {
            class: props.indeterminate ? "v-progress-linear__slide" : undefined,
            style: {
              position: "absolute",
              inset: "0 auto 0 0",
              width: props.indeterminate ? "40%" : `${props.modelValue}%`,
              background: props.color,
              transition: "width 0.6s ease",
            },
          }),
        ],
      );
  },
});

const style = document.createElement("style");
style.textContent = `@keyframes v-progress-linear-slide { from { left: -40%; } to { left: 100%; } }
.v-progress-linear__slide { animation: v-progress-linear-slide 1.4s ease-in-out infinite; }`;
document.head.appendChild(style);
