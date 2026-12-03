<template>
  <div class="ai-page wa-scope">
    <template v-if="!report">
      <!-- ---- copied from pages/tools/ai-chat-analyzer.vue (WEB_VERSION) ----
           The "ask" block: who the reader is, what they want to know, what
           the chat doesn't show. Not the sample chat's parts. -->
      <div class="ask">
        <h3 class="ask__title">{{ t("toolsAi.askTitle") }}</h3>
        <div v-if="people.length > 1" class="ask__group">
          <p class="ask__label">{{ t("toolsAi.askMeLabel") }}</p>
          <div class="ask__chips">
            <button
              v-for="person in people"
              :key="person"
              type="button"
              class="chip"
              :class="{ 'chip--on': me === person }"
              @click="me = me === person ? null : person"
            >
              {{ person }}
            </button>
          </div>
        </div>
        <div class="ask__group">
          <p class="ask__label">{{ t("toolsAi.askLabel") }}</p>
          <div class="ask__chips">
            <button
              v-for="preset in presets"
              :key="preset.id"
              type="button"
              class="chip"
              :class="{ 'chip--on': question === preset.id }"
              @click="question = question === preset.id ? null : preset.id"
            >
              {{ preset.label }}
            </button>
          </div>
          <textarea
            v-if="question === 'custom'"
            v-model="customQuestion"
            class="ask__input"
            rows="2"
            :maxlength="MAX_QUESTION_CHARS"
            :placeholder="t('toolsAi.askCustomPlaceholder')"
          />
          <p v-if="askBlocked" class="ask__hint">
            {{ t("toolsAi.askNeedsMe") }}
          </p>
          <p v-if="aboutBothOf" class="ask__note">
            {{ t("toolsAi.askAboutBoth", { name: aboutBothOf }) }}
          </p>
        </div>
        <div class="ask__group">
          <label class="ask__label" for="ai-background">
            {{ t("toolsAi.askBackgroundLabel") }}
          </label>
          <textarea
            id="ai-background"
            v-model="background"
            class="ask__input"
            rows="2"
            :maxlength="MAX_BACKGROUND_CHARS"
            :placeholder="t('toolsAi.askBackgroundPlaceholder')"
            aria-describedby="ai-background-note"
          />
          <p id="ai-background-note" class="ask__note">
            {{ t("toolsAi.askBackgroundNote") }}
          </p>
        </div>
      </div>
      <!-- ---- end of copy ---- -->

      <div class="run">
        <button type="button" class="run__button" :disabled="!!running || askBlocked" @click="run">
          {{ t("toolsAi.localButton") }}
        </button>
        <div v-if="running" class="ai-progress" role="status">
          <div class="ai-progress__bar"><div class="ai-progress__fill" :style="{ width: `${barValue}%` }" /></div>
          <p>{{ progressText }}</p>
        </div>
      </div>
    </template>

    <template v-else>
      <AiReport :report="report" />
    </template>
  </div>
</template>

<script lang="ts">
import { ref, shallowRef } from "vue";

/** The chat's messages, parsed as the site parses them; set by ai.ts. */
export const chatMessages = shallowRef<any[] | null>(null);
/** A reading made before, shown instead of the form; set by ai.ts. */
export const savedReport = ref<any | null>(null);
/** Ask from the app: start over with the form. */
export const resetToken = ref(0);
/**
 * The question the app opened the page with (the results' AI chips and
 * lenses, Wrapped's last slide), as the site's `?ask=`; set by ai.ts.
 */
export const askFromApp = ref<string | null>(null);
</script>

<script lang="ts" setup>
/**
 * The site's AI chat analysis for the app, on the device: the "ask" form of
 * pages/tools/ai-chat-analyzer.vue, its on-device run (analyzeLocally in
 * utils/ai/localModel.ts, with Apple's model in place of WebLLM, see ai.ts)
 * and its report (components/ai/AiReport.vue). Cloud, sample, sharing and
 * coach parts are the website's.
 */
import { computed, watch } from "vue";
import { useI18n } from "vue-i18n";
import AiReport from "../web/components/ai/AiReport.vue";
import { AI_QUESTIONS } from "~/utils/ai/questions";
import { writeToReader } from "~/utils/ai/sendReading";
import { buildDigest, countLines, readerText, restoreNames, tidyInsights } from "~/utils/ai/digest";
import { analyzeLocally, localTranscriptChars, type AiProgress, type LocalModel } from "~/utils/ai/localModel";
import { localErrorKey } from "~/utils/ai/localErrors";
import {
  AI_LANGUAGES,
  MAX_BACKGROUND_CHARS,
  MAX_QUESTION_CHARS,
  type AiAsk,
  type AiLanguage,
} from "~/functions/src/ai/insights";
import { participantMessages } from "~/utils/utils";
import { getTargetYear } from "~/utils/wrapped/dateUtils";
import { native } from "./common";

const { t, locale } = useI18n();

/**
 * Apple's on-device model, as analyzeLocally sees a model: 4k tokens of
 * context, like the phone model the site was tuned on, read in parts a
 * little smaller than that one's (Apple counts the answer in the 4k too).
 */
const APPLE: LocalModel = {
  id: "apple-on-device",
  downloadMb: 0,
  partChars: 4_000,
  maxParts: 5,
  qwen: false,
  small: true,
};

// ---- as the page: who wrote, and what is asked
const people = computed<string[]>(() => {
  if (!chatMessages.value) return [];
  const counts = new Map<string, number>();
  for (const m of participantMessages(chatMessages.value) as any[]) {
    counts.set(m.author, (counts.get(m.author) ?? 0) + 1);
  }
  return [...counts.entries()].sort((a, b) => b[1] - a[1]).map(([name]) => name);
});
const me = ref<string | null>(null);
const question = ref<string | null>(null);
const customQuestion = ref("");
const background = ref("");
const presets = computed(() => [
  ...AI_QUESTIONS.map((p) => ({ ...p, label: t(`toolsAi.ask_${p.id}`) })),
  { id: "custom", needsMe: false, label: t("toolsAi.askCustom") },
]);
const askBlocked = computed(
  () => !me.value && people.value.length > 1 && !!presets.value.find((p) => p.id === question.value)?.needsMe,
);
const askedQuestion = computed(() =>
  question.value === "custom"
    ? customQuestion.value.trim()
    : (presets.value.find((p) => p.id === question.value)?.label ?? ""),
);
const askedPreset = computed(() => (askedQuestion.value ? question.value : null));
const aboutBothOf = computed(() =>
  me.value && !writeToReader(askedPreset.value, people.value)
    ? people.value.find((person) => person !== me.value)
    : null,
);
function askFor(names: Record<string, string>, anonymize: (_text: string) => string): AiAsk | undefined {
  const ask: AiAsk = {
    me: writeToReader(askedPreset.value, people.value)
      ? Object.keys(names).find((alias) => names[alias] === me.value)
      : undefined,
    question: readerText(anonymize, askedQuestion.value, MAX_QUESTION_CHARS),
    background: readerText(anonymize, background.value, MAX_BACKGROUND_CHARS),
  };
  return ask.me || ask.question || ask.background ? ask : undefined;
}
// As the page picks the question its link names (`?ask=`, in its onMounted).
watch(
  askFromApp,
  (ask) => {
    if (!ask) return;
    if (presets.value.some((p) => p.id === ask)) {
      question.value = ask;
    } else if (ask === "year") {
      // ?ask=year, from Wrapped: their year, asked in their words they can
      // still change.
      question.value = "custom";
      customQuestion.value = t("wrappedAi.question", { year: getTargetYear() });
    }
  },
  { immediate: true },
);
const language = computed<AiLanguage>(() =>
  locale.value in AI_LANGUAGES ? (locale.value as AiLanguage) : "en",
);

// ---- running it
const running = ref(false);
const progress = ref<AiProgress | null>(null);
const report = ref<any | null>(null);

watch(savedReport, (saved) => (report.value = saved), { immediate: true });
watch(resetToken, () => {
  report.value = null;
  window.scrollTo({ top: 0 });
});

const progressText = computed(() => {
  const p = progress.value;
  if (p?.phase === "read") return t("toolsAi.progressRead", { part: p.done + 1, total: p.total });
  if (p?.phase === "write" && p.total > 1) return t("toolsAi.progressWrite");
  return t("toolsAi.progressLocal");
});
const barValue = computed(() => {
  const p = progress.value;
  if (!p || p.phase === "download") return 4;
  const steps = p.total > 1 ? p.total + 1 : 1;
  return Math.round(((p.phase === "read" ? p.done : steps - 1) / steps) * 100) + 4;
});

async function run() {
  if (!chatMessages.value || running.value) return;
  running.value = true;
  progress.value = null;
  native("busy", true);
  try {
    const {
      digest,
      names,
      anonymize,
      messages: anonymized,
      counts,
    } = buildDigest(chatMessages.value, localTranscriptChars(APPLE));
    if (!digest.totalMessages) throw new Error("no_messages");
    const ask = askFor(names, anonymize);
    // As the page: the preset picks which counts and excerpt answer it, and
    // the counts make the reading's numbers match the results page's.
    const local = await analyzeLocally(
      APPLE,
      digest,
      language.value,
      (p) => (progress.value = p),
      ask && { ...ask, preset: askedPreset.value },
      anonymized,
      counts,
    );
    const made = {
      kind: "ai",
      version: 1,
      insights: tidyInsights(restoreNames(local.insights, names)),
      question: askedQuestion.value,
      asked: { preset: askedPreset.value, toReader: !!ask?.me },
      ranOn: "local",
      locked: null,
      coverage: {
        total: digest.totalMessages,
        from: digest.firstDate,
        to: digest.lastDate,
        read: local.parts.reduce((sum, part) => sum + countLines(part), 0),
        parts: local.parts.length,
      },
    };
    report.value = made;
    native("report", JSON.stringify(made));
    window.scrollTo({ top: 0 });
  } catch (error: any) {
    const message = String(error?.message ?? error);
    // The app says what went wrong, in its words: the site's mention its
    // cloud AI and browsers.
    const key = ["local_invalid", "no_messages"].includes(message) ? message : localErrorKey(message);
    native("failed", { key, message });
  } finally {
    running.value = false;
    native("busy", false);
  }
}
</script>

<style lang="scss">
.ai-page {
  min-height: 100vh;
  box-sizing: border-box;
  padding: 16px 16px calc(32px + env(safe-area-inset-bottom, 0px));
  background: #f5f5f7;
  color: #1d1d1f;
  font-family: -apple-system, system-ui, "Segoe UI", Roboto, sans-serif;
  -webkit-font-smoothing: antialiased;
  -webkit-text-size-adjust: 100%;
}
.ai-page *,
.ai-page *::before,
.ai-page *::after {
  box-sizing: border-box;
}
.ai-page button,
.ai-page textarea {
  font: inherit;
}

/* ---- copied from pages/tools/ai-chat-analyzer.vue's styles (WEB_VERSION) ---- */
.ask {
  text-align: left;
  background: #fff;
  border-radius: 20px;
  padding: clamp(1.2rem, 3vw, 1.6rem);
  margin-bottom: 1.25rem;
  box-shadow: 0 4px 22px rgba(0, 0, 0, 0.06);
  display: grid;
  gap: 1rem;

  &__title {
    font-size: 1.1rem;
    font-weight: 700;
    color: #1d1d1f;
    margin: 0;
  }

  &__group {
    display: grid;
    gap: 0.5rem;
  }

  &__label {
    font-size: 0.9rem;
    color: rgba(29, 29, 31, 0.7);
    margin: 0;
  }

  &__chips {
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem;
  }

  &__input {
    width: 100%;
    border: 1px solid rgba(29, 29, 31, 0.2);
    border-radius: 12px;
    padding: 0.7rem 0.9rem;
    font: inherit;
    color: #1d1d1f;
    background: #fff;
  }

  &__hint {
    font-size: 0.85rem;
    color: #b45309;
    margin: 0;
  }

  &__note {
    font-size: 0.82rem;
    color: rgba(29, 29, 31, 0.6);
    margin: 0;
  }
}

.chip {
  border: 1px solid rgba(29, 29, 31, 0.18);
  border-radius: 100px;
  padding: 0.45rem 0.9rem;
  font-size: 0.9rem;
  color: #1d1d1f;
  background: #fff;
  overflow-wrap: anywhere;

  &--on {
    background: #1d1d1f;
    border-color: #1d1d1f;
    color: #fff;
  }
}

.ai-progress {
  margin-top: 1.5rem;
  display: grid;
  gap: 0.5rem;
}
/* ---- end of copy ---- */

.run {
  display: grid;
}
.run__button {
  border: 0;
  border-radius: 100px;
  padding: 0.95rem 1.5rem;
  background: #21a68d;
  color: #fff;
  font-weight: 600;
  font-size: 1.05rem;
  box-shadow: 0 10px 30px rgba(33, 166, 141, 0.35);
}
.run__button:disabled {
  opacity: 0.5;
}
.ai-progress p {
  margin: 0;
  font-size: 0.95rem;
}
/* As the site's v-progress-linear, in its teal. */
.ai-progress__bar {
  height: 4px;
  border-radius: 4px;
  background: rgba(33, 166, 141, 0.18);
  overflow: hidden;
}
.ai-progress__fill {
  height: 100%;
  background: #21a68d;
  transition: width 0.6s ease;
}
</style>
