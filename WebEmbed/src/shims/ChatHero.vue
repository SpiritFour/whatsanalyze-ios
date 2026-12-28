<template>
  <!-- A tool page's hero: in the app only its slot. Unseen where it is just
       the upload box (ToolDropzone.vue); shown where it holds the tool. -->
  <div :hidden="!toolChat.showHero"><slot /></div>
</template>

<script setup lang="ts">
import { toolChat } from "../toolChat";
</script>
