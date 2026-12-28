<template>
  <!-- The website's upload box, in the app: the chat is already chosen, so
       nothing is shown; the page gets it as soon as it is mounted. -->
  <span hidden />
</template>

<script setup lang="ts">
/**
 * Stands in for ~/components/tools/ToolDropzone.vue in the app's tool pages.
 * Hands the page the app's chat exactly as the real one hands it a dropped
 * export: parsed by the site's own parseChatFile, analysed for the page's
 * tool by the site's own analyzer (as its showChat does), then `analyzed`.
 */
import { onMounted } from "vue";
import {
  analyzeHeatmap,
  analyzeInactivity,
  analyzeMessages,
  analyzeWords,
  parseChatFile,
} from "~/composables/useChatTool";
import { analyzed, toolChat } from "../toolChat";

const props = withDefaults(defineProps<{ toolType?: string }>(), { toolType: "inactivity" });
const emit = defineEmits(["analyzed", "reset", "me"]);
// Another chat is chosen in the app's library.
const toLibrary = () => navigateTo("/");
defineExpose({ chooseFile: toLibrary, loadSample: toLibrary });

onMounted(async () => {
  // "What should I reply?" opened without a chat.
  if (!toolChat.text) return;
  const file = new File([toolChat.text], "_chat.txt", { type: "text/plain" });
  const { messages, attachments, source, durationMs } = await parseChatFile(file);
  const analysis =
    props.toolType === "ai"
      ? { messages }
      : props.toolType === "messages"
        ? analyzeMessages(messages, durationMs)
        : props.toolType === "words"
          ? analyzeWords(messages, durationMs)
          : props.toolType === "heatmap"
            ? analyzeHeatmap(messages, durationMs)
            : analyzeInactivity(messages, durationMs);
  if (!analysis) throw new Error("No participant messages");
  analyzed.value = true;
  emit("analyzed", { analysis, messages, attachments, source, sample: toolChat.sample, me: toolChat.me });
});
</script>
