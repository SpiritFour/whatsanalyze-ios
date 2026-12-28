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
 * visitor's own chat, without shared stories, the upload flow or SEO. The slide
 * list below is copied from results.vue; when the web adds or reorders a
 * slide, copy it again (see README.md).
 */
import { computed, provide, reactive, ref, watch } from "vue";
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
import AiCard from "~/components/wrapped/Stories/AiCard.vue";
import Finale from "~/components/wrapped/Stories/Finale.vue";
import { filledCards } from "~/utils/wrapped/aiCards";
import { aiSlides, aiSlidesState, makeSlides, openStorySlides, prepareSample } from "~/utils/wrapped/aiSlides";
import { loadSampleSlides, mixIntoStory, sampleSlides } from "~/utils/wrapped/aiSampleSlides";
import {
  readPictureConsent,
  rememberPictureConsent,
  startWrappedPicture,
} from "~/utils/wrapped/picture";
import { useLibrary } from "~/composables/useLibrary";
import { appPro } from "./aiState";
import { memoryNow } from "./shims/library";

const statsStore = useStatsStore();
const { result, isSample } = storeToRefs(statsStore);

const { t, locale } = useI18n();
const { $functions } = useNuxtApp();
const library = useLibrary();

// What results.vue works out for the reader's own story (WEB_VERSION),
// without shared stories, the upload flow and the picture's A/B test.
const wrappedAi = true;
const isSharedStory = computed(() => false);
const ownStory = computed(() => !!result.value && !isSample.value);
const aiOffered = ownStory;
const highlightsNow = () => result.value?.getHighlights ?? null;
const onDevice = {
  chat: async () => ((await library.restoreActive())?.messages ?? null) as any,
  picture: (messages: any, key: string) => library.sharePicture(messages, key),
  keep: (messages: any, key: string, picture: any) => void library.keepSharePicture(messages, key, picture),
  slides: (messages: any, key: string) => library.wrappedCards(messages, key),
  keepSlides: (messages: any, key: string, slides: any) => void library.keepWrappedCards(messages, key, slides),
};

// The illustrated picture: asked once, on the first slide; on yes it is
// drawn while they watch.
const pictureConsent = ref<boolean | null>(null);
const drawPicture = () => {
  const highlights = highlightsNow();
  if (ownStory.value && highlights) void startWrappedPicture($functions, highlights, locale.value, onDevice);
};
const picture = {
  ask: computed(() => ownStory.value && pictureConsent.value === null),
  answer: (granted: boolean) => {
    pictureConsent.value = granted;
    rememberPictureConsent(granted);
    if (granted) drawPicture();
  },
};

// The AI slides, for Pro.
const ai = {
  subscribed: computed(() => appPro.value),
  make: () => {
    const highlights = highlightsNow();
    if (!highlights || !appPro.value) return;
    void makeSlides($functions, highlights, locale.value, { email: "app", subscriptionId: "app" }, onDevice);
  },
  prepare: async () => {
    const highlights = highlightsNow();
    return !!highlights && !!(await prepareSample(highlights, onDevice.chat));
  },
};

watch(
  result,
  () => {
    if (isSample.value) return void loadSampleSlides(locale.value, t);
    const highlights = highlightsNow();
    if (!highlights) return;
    pictureConsent.value = readPictureConsent();
    void openStorySlides(highlights, onDevice);
    if (pictureConsent.value) drawPicture();
  },
  { immediate: true },
);

provide(STORY_CONTEXT, {
  isShared: isSharedStory,
  isSample: computed(() => isSample.value),
  guesses: reactive({}),
  picture,
  get ai() {
    return aiOffered.value ? ai : undefined;
  },
  me: { name: computed(() => (ownStory.value ? (memoryNow().me ?? null) : null)) },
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
  // The AI's cards, once a subscriber had them written on the last slide.
  // The sample's story has them too, to show what Pro adds.
  const sample = !!wrappedAi && isSample.value && !isSharedStory.value;
  const cards = sample
    ? sampleSlides.value
    : wrappedAi && isSharedStory.value
      ? data.aiSlides
      : aiOffered.value && aiSlidesState.value === "ready"
        ? aiSlides.value
        : null;
  const aiCards = (highlights && cards ? filledCards(cards) : []).map(
    ({ name, kind, duration }) => ({
      kind,
      slide: { name, component: AiCard, props: { kind, sample }, duration },
    }),
  );
  // The sample's come one by one between the free slides, one's own at the
  // end: they are written while the reader is on the last slide.
  const story = sample
    ? mixIntoStory(list, aiCards)
    : [...list, ...aiCards.map(({ slide }) => slide)];
  return [...story, { name: "Finale", component: Finale }];
});
// ---- end of copy ----
</script>

<style>
/* The site's price in euros beside "With Pro": the app sells at the App
   Store's price, which its paywall shows. */
.ai-offer__note:has(> b) {
  font-size: 0 !important;
}
.ai-offer__note > b {
  font-size: 0.75rem;
}
</style>
