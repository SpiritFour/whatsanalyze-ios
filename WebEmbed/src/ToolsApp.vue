<template>
  <div class="tools-page">
    <component :is="page" v-if="page" />
  </div>
</template>

<script lang="ts">
import { shallowRef } from "vue";

/** The tool page on screen; set by tools.ts. */
export const page = shallowRef<unknown>(null);
</script>

<script lang="ts" setup>
/**
 * One of the site's tool pages (pages/tools/*.vue), verbatim, for the app's
 * chat. What the app leaves out (the hero, the explaining and selling
 * sections) is decided by the stand-ins in shims/landing.ts.
 */
</script>

<style>
/* The site's light page, in its font and ink, as the analysis screen. */
.tools-page {
  min-height: 100vh;
  box-sizing: border-box;
  padding-bottom: calc(24px + env(safe-area-inset-bottom, 0px));
  background: #f5f5f7;
  color: #1d1d1f;
  font-family: -apple-system, system-ui, "Segoe UI", Roboto, sans-serif;
  -webkit-font-smoothing: antialiased;
  -webkit-text-size-adjust: 100%;
}
.tools-page *,
.tools-page *::before,
.tools-page *::after {
  box-sizing: border-box;
}

/* The results' own next step on the site is the AI analysis, or a link to
   the website's analyzer: neither is in the app (the app has the analysis
   on its own screen). Website class names, from losing-interest.vue and
   always-texting-first.vue. */
.tools-page .result__next,
.tools-page .next-step {
  display: none !important;
}
</style>
