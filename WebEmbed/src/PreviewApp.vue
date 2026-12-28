<template>
  <div v-if="cover" class="app-cover">
    <CoverPreview v-bind="cover" />
  </div>
  <ChatPreview v-else-if="html" class="app-preview" :html="html" :css="css" :background="background" :label="label" />
</template>

<script lang="ts">
import { ref, shallowRef } from "vue";

/** What the preview shows; set by preview.ts. */
export const html = ref("");
export const css = ref("");
export const background = ref("");
export const label = ref("");
/** The cover page instead of the chat: CoverPreview.vue's props. */
export const cover = shallowRef<Record<string, any> | null>(null);
</script>

<script lang="ts" setup>
/** The PDF tool's live previews (components/tools/ChatPreview.vue, CoverPreview.vue), alone. */
import ChatPreview from "~/components/tools/ChatPreview.vue";
import CoverPreview from "~/components/tools/CoverPreview.vue";
</script>

<style>
/* The preview fills the app's preview box, which has its own frame. */
.app-preview.chat-preview {
  height: 100vh;
  max-height: none !important;
  border-radius: 0 !important;
  box-shadow: none !important;
}
/* The whole cover page in the box, as tall as it is. */
.app-cover {
  width: min(100vw - 24px, (100vh - 24px) / 1.414);
  margin: 12px auto;
}
</style>
