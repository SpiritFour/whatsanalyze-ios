<template>
  <ChatPreview v-if="html" class="app-preview" :html="html" :css="css" :label="label" />
</template>

<script lang="ts">
import { ref } from "vue";

/** What the preview shows; set by preview.ts. */
export const html = ref("");
export const css = ref("");
export const label = ref("");
</script>

<script lang="ts" setup>
/** The PDF tool's live preview (components/tools/ChatPreview.vue), alone. */
import ChatPreview from "~/components/tools/ChatPreview.vue";
</script>

<style>
/* The preview fills the app's preview box, which has its own frame. */
.app-preview.chat-preview {
  height: 100vh;
  max-height: none !important;
  border-radius: 0 !important;
  box-shadow: none !important;
}
</style>
