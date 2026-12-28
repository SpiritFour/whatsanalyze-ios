<template>
  <div class="ai-page">
    <component :is="page" v-if="page" :key="run" />
  </div>
</template>

<script lang="ts">
import { ref, shallowRef } from "vue";

/** The site's page on screen (ai.ts), and a count to start it afresh. */
export const page = shallowRef<unknown>(null);
export const run = ref(0);
</script>

<script lang="ts" setup>
/**
 * The site's AI chat analysis (pages/tools/ai-chat-analyzer.vue) or "What
 * should I reply?" (pages/tools/what-to-reply.vue), verbatim, for the app's
 * chat. What the app leaves out of a page (hero, explaining and selling
 * sections) is decided by the stand-ins in shims/landing.ts.
 */
</script>

<style lang="scss">
/* The page in the app: phone margins, and the system's font as in the app's
   own screens. */
.ai-page {
  min-height: 100vh;
  padding-bottom: env(safe-area-inset-bottom, 0px);
  background: var(--wa-surface-light);
  font-family: -apple-system, system-ui, sans-serif;
  -webkit-text-size-adjust: 100%;

  .landing-page {
    background: transparent;
  }
  .landing-section {
    padding: 20px 16px 28px;
  }
  .reply-card {
    margin: 12px 16px 28px;
  }
  .reply-note {
    margin: 16px 20px 0;
    color: var(--wa-ink-muted);
    text-align: center;
  }
  /* The screen's own title says it; the choices start at the top. */
  #ai-choose .landing-section__eyebrow,
  #ai-choose .landing-section__text {
    display: none;
  }
  /* "Open the full analyzer": the analysis is one step back in the app. */
  .report-actions > a {
    display: none;
  }
}
</style>
