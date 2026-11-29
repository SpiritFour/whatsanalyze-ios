<template>
  <!-- As layouts/wrapped.vue frames the story on the site, without the site's
       header and footer: the app has its own close button. -->
  <!-- No site header here: the progress strip goes just below the status
       bar (the carousel offsets it by --wa-header-height). -->
  <div
    class="wrapped-scope bg-surface-dark w-full min-h-screen text-gray-300"
    style="--wa-header-height: env(safe-area-inset-top, 0px)"
  >
    <main class="text-white font-sans">
      <WrappedStoryCarousel v-if="result" :slides="slides" :duration="6500" />
    </main>
  </div>
</template>

<script lang="ts" setup>
/**
 * The story page for the app: what pages/wrapped/results.vue does for the
 * visitor's own chat, without share links, the library or SEO. The slide
 * list below is copied from results.vue; when the web adds or reorders a
 * slide, copy it again (see README.md).
 */
import { computed, provide, reactive } from "vue";
import { storeToRefs } from "pinia";
import { useStatsStore } from "~/stores/wrapped/stats";
import { STORY_CONTEXT, type StorySlide } from "~/utils/wrapped/story";
import Cover from "~/components/wrapped/Stories/Cover.vue";
import FirstMessages from "~/components/wrapped/Stories/FirstMessages.vue";
import Total from "~/components/wrapped/Stories/Total.vue";
import Guess from "~/components/wrapped/Stories/Guess.vue";
import Clock from "~/components/wrapped/Stories/Clock.vue";
import Podium from "~/components/wrapped/Stories/Podium.vue";
import TextingAge from "~/components/wrapped/Stories/TextingAge.vue";
import Records from "~/components/wrapped/Stories/Records.vue";
import Roles from "~/components/wrapped/Stories/Roles.vue";
import Words from "~/components/wrapped/Stories/Words.vue";
import Rhythm from "~/components/wrapped/Stories/Rhythm.vue";
import Funniest from "~/components/wrapped/Stories/Funniest.vue";
import SoftSide from "~/components/wrapped/Stories/SoftSide.vue";
import LeftOnRead from "~/components/wrapped/Stories/LeftOnRead.vue";
import Chemistry from "~/components/wrapped/Stories/Chemistry.vue";
import Stuff from "~/components/wrapped/Stories/Stuff.vue";
import Finale from "~/components/wrapped/Stories/Finale.vue";

const statsStore = useStatsStore();
const { result, isSample } = storeToRefs(statsStore);

provide(STORY_CONTEXT, {
  isShared: computed(() => false),
  isSample: computed(() => isSample.value),
  guesses: reactive({}),
});

// ---- copied from pages/wrapped/results.vue (WEB_VERSION) ----
const slides = computed<StorySlide[]>(() => {
  const data = result.value;
  if (!data) return [];
  const highlights = data.getHighlights ?? null;
  const people = highlights?.people ?? [];
  const emojis = data.getMostUsedEmojis?.globalTop5Emojis ?? [];
  const months = Object.values(data.getNumberOfMessagesPerMonth ?? {});
  const list: StorySlide[] = [{ name: "Cover", component: Cover }];
  const add = (name: string, component: StorySlide["component"], extra = {}) =>
    list.push({ name, component, ...extra });

  if (Object.keys(data.getFirstMessages ?? {}).length) {
    add("FirstMessages", FirstMessages);
  }
  if (highlights) {
    add("Total", Total);
    if (people.length > 1 && people[0].messages > people[1].messages) {
      add("GuessTalker", Guess, { props: { kind: "talker" } });
    }
    add("Clock", Clock);
  }
  if (emojis.length >= 3 && emojis[0].count > emojis[1].count) {
    add("GuessEmoji", Guess, { props: { kind: "emoji" } });
  }
  if (emojis.length) add("Podium", Podium);
  if (highlights) {
    // Who's funnier, then the joke: only when the laughs have a clear winner.
    const laughs = people
      .map((person) => person.laughsCaused ?? 0)
      .sort((a, b) => b - a);
    if (people.length > 1 && laughs[0] >= 5 && laughs[0] > laughs[1]) {
      add("GuessFunny", Guess, { props: { kind: "funny" } });
    }
    if (highlights.funniest) {
      add("Funniest", Funniest, { duration: 8000 });
    }
    if (people.some((person) => person.age !== null)) {
      // The slides with a card to share get the time to reach for it.
      add("TextingAge", TextingAge, { duration: 12000 });
    }
    const said = people.reduce(
      (sum, person) =>
        sum + Object.values(person.phrases ?? {}).reduce((a, b) => a + b, 0),
      0,
    );
    if (said >= 5) add("SoftSide", SoftSide, { duration: 9000 });
    add("Records", Records, { duration: 9000 });
    if (people.filter((person) => person.medianReplyMin !== null).length > 1) {
      add("GuessReplier", Guess, { props: { kind: "replier" } });
    }
    if (highlights.burst || highlights.waited) {
      add("LeftOnRead", LeftOnRead, { duration: 9000 });
    }
    if (highlights.chemistry) {
      add("Chemistry", Chemistry, { duration: 12000 });
    }
    if (people.some((person) => person.role)) {
      add("Roles", Roles, { duration: 12000 });
    }
    if (people.some((person) => person.words3.length)) {
      add("Words", Words, { duration: 8000 });
    }
    const stuff = highlights.stuff;
    if (stuff) {
      const sent = Object.entries(stuff)
        .filter(([kind]) => kind !== "deleted" && kind !== "edited")
        .reduce((sum, [, count]) => sum + count, 0);
      if (sent >= 5 || stuff.deleted > 0) {
        add("Stuff", Stuff, { duration: 8000 });
      }
    }
  }
  if (months.some((perMonth) => Object.keys(perMonth).length)) {
    add("Rhythm", Rhythm, { duration: 8000 });
  }
  add("Finale", Finale);
  return list;
});
// ---- end of copy ----
</script>
