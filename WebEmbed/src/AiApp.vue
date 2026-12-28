<template>
  <div class="ai-page wa-scope">
    <template v-if="!report">
      <!-- The AI tools (what to reply, same fight again) say what comes -->
      <p v-if="intro" class="intro">{{ intro }}</p>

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

      <!-- ---- copied from pages/tools/ai-chat-analyzer.vue (WEB_VERSION) ----
           The two ways to run it: the anonymized cloud AI, and the device.
           Not the sample, the model download or the fallbacks for browsers. -->
      <div class="mode-grid">
        <div
          v-for="mode in modes"
          :key="mode.id"
          class="mode-card"
          :class="mode.id === 'cloud' ? 'mode-card--featured' : 'mode-card--alt'"
          :data-mode="mode.id"
        >
          <div class="mode-card__head">
            <v-icon size="28" :color="mode.color">{{ mode.icon }}</v-icon>
            <div>
              <h3 class="mode-card__title">{{ mode.title }}</h3>
              <span class="mode-card__tag mono-label">{{ mode.tag }}</span>
            </div>
          </div>
          <ul class="mode-card__list">
            <li v-for="pro in mode.pros" :key="pro">
              <v-icon size="18" color="#21a68d">mdi-check-circle-outline</v-icon>
              {{ pro }}
            </li>
            <li v-for="con in mode.cons" :key="con" class="mode-card__con">
              <v-icon size="18" color="#a0aec0">mdi-minus-circle-outline</v-icon>
              {{ con }}
            </li>
          </ul>

          <p v-if="mode.unavailable" class="mode-card__note">
            {{ mode.unavailable }}
          </p>
          <button
            v-else
            type="button"
            class="mode-card__btn"
            :class="{ 'mode-card__btn--secondary': mode.id === 'local' }"
            :disabled="running !== null || askBlocked || (mode.id === 'cloud' && allowance?.remaining === 0)"
            @click="run(mode.id)"
          >
            {{ mode.button }}
          </button>
          <!-- Not Pro: the button above runs the free preview -->
          <a v-if="mode.id === 'cloud' && !appPro" href="#" role="button" class="mode-card__link" @click.prevent="unlock">
            {{ t("toolsAi.cloudSubscribe") }}
          </a>
          <!-- Right under the button that started it -->
          <div v-if="running === mode.id" class="ai-progress" role="status">
            <v-progress-linear
              :model-value="mode.id === 'local' ? barValue : 0"
              :indeterminate="mode.id === 'cloud'"
              color="#21a68d"
              rounded
            />
            <p>{{ mode.id === "cloud" ? t("toolsAi.progressCloud") : progressText }}</p>
          </div>
          <p v-if="errorKey && errorMode === mode.id" class="ai-error" role="alert">
            <v-icon size="18">mdi-alert-circle-outline</v-icon>
            {{ t(`toolsAi.error_${errorKey}`) }}
          </p>
          <!-- Today's allowance, so the limit is no surprise -->
          <p v-if="mode.id === 'cloud' && appPro && allowance" class="mode-card__allowance">
            {{ allowance.remaining ? t("toolsAi.cloudAllowance", allowance) : t("toolsAi.cloudAllowanceOut") }}
          </p>
          <!-- Names the AI provider next to the button: App Review 5.1.2(i) -->
          <p v-if="mode.id === 'cloud'" class="mode-card__fineprint">
            {{ t("appAi.leavesText") }}
          </p>
        </div>
      </div>

      <details class="sent-preview">
        <summary>{{ t("toolsAi.previewToggle") }}</summary>
        <p><strong>{{ t("appAi.leaves") }}:</strong> {{ t("toolsAi.cloudConsent") }}</p>
        <p>{{ t("toolsAi.previewText") }}</p>
        <pre>{{ cloudPreview }}</pre>
      </details>
      <!-- ---- end of copy ---- -->
    </template>

    <template v-else>
      <AiReport :report="report" />
      <!-- A free preview: the report's own button is the website's (a link
           to its subscribe page); here it opens the app's paywall. -->
      <button v-if="report.locked && !appPro" type="button" class="run__button unlock" @click="unlock">
        {{ t("toolsAi.lockedButton") }}
      </button>

      <!-- Keep talking, after a cloud reading: the site's coach, its cloud
           calls through the app. After a free preview, a few free replies. -->
      <template v-if="report.ranOn === 'cloud' && chatMessages">
        <div v-if="coachNeedsMe" id="ai-coach-me" class="ask coach-me">
          <h3 class="ask__title">{{ t("appAi.coachMeTitle") }}</h3>
          <p class="ask__note">{{ t("appAi.coachMeText") }}</p>
          <div class="ask__chips">
            <button v-for="person in people" :key="person" type="button" class="chip" @click="coachMe = person">
              {{ person }}
            </button>
          </div>
        </div>
        <div id="ai-coach">
          <AiCoach
            :key="`${report.insights.summary}:${coachMe ?? ''}`"
            :chat="chatMessages"
            mode="cloud"
            :language="language"
            :local-model="null"
            :me="coachMe"
            :summary="report.insights.summary"
            :background="report.background ?? ''"
            :free="!!report.locked && !appPro"
            :initial-kind="coachFirst ? 'reply' : 'ask'"
            @allowance="allowance = $event"
          />
        </div>
      </template>
      <!-- Read on the device: the cloud can still be compared -->
      <button v-else-if="report.ranOn === 'local'" type="button" class="mode-card__btn mode-card__btn--secondary try-cloud" @click="tryCloud">
        {{ t("toolsAi.tryCloud") }}
      </button>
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
/**
 * Which AI tool opened the page, if one did: "what-to-reply" (the coach
 * opens on reply help, as the site's `?coach=reply`) or "same-fight-again".
 */
export const toolFromApp = ref<string | null>(null);
/**
 * Can Apple's on-device model run: "available", or why not (notEnabled,
 * notReady, notEligible, unavailable); set by ai.ts.
 */
export const onDeviceState = ref<string>("available");
</script>

<script lang="ts" setup>
/**
 * The site's AI chat analysis for the app: the "ask" form and the two ways
 * to run it of pages/tools/ai-chat-analyzer.vue, its report
 * (components/ai/AiReport.vue) and its coach (components/ai/AiCoach.vue).
 *
 * - Cloud: the digest, anonymized here by the site's own utils/ai/digest.js,
 *   goes to the site's Cloud Functions through the app
 *   (shims/cloudModel.ts → App/Core/Cloud/CloudAI.swift), which adds the
 *   Pro proof. Without Pro it is the site's free preview.
 * - On the device: analyzeLocally (utils/ai/localModel.ts) with Apple's
 *   model in place of WebLLM (ai.ts). Nothing leaves the iPhone.
 *
 * Not the website's sample chat, share links, model download or library.
 */
import { computed, nextTick, watch } from "vue";
import { useI18n } from "vue-i18n";
import AiReport from "../web/components/ai/AiReport.vue";
import AiCoach from "../web/components/ai/AiCoach.vue";
import { AI_QUESTIONS } from "~/utils/ai/questions";
import { writeToReader } from "~/utils/ai/sendReading";
import { buildDigest, countLines, readerText, restoreNames, tidyInsights } from "~/utils/ai/digest";
import { analyzeLocally, localTranscriptChars, type AiProgress, type LocalModel } from "~/utils/ai/localModel";
import { localErrorKey } from "~/utils/ai/localErrors";
import { analyzeInCloud, getCloudAllowance, type CloudAllowance } from "~/utils/ai/cloudModel";
import {
  AI_LANGUAGES,
  CLOUD_TRANSCRIPT_CHARS,
  MAX_BACKGROUND_CHARS,
  MAX_QUESTION_CHARS,
  PREVIEW_TRANSCRIPT_CHARS,
  type AiAsk,
  type AiLanguage,
} from "~/functions/src/ai/insights";
import { participantMessages } from "~/utils/utils";
import { getTargetYear } from "~/utils/wrapped/dateUtils";
import { appPro, keptCoach } from "./aiState";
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

type Mode = "cloud" | "local";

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
/** "What should I reply?" opens the coach on reply help (`?coach=reply`). */
const coachFirst = computed(() => toolFromApp.value === "what-to-reply");
const intro = computed(() =>
  toolFromApp.value === "what-to-reply"
    ? t("appAi.introWhatToReply")
    : toolFromApp.value === "same-fight-again"
      ? t("appAi.introSameFight")
      : "",
);

// ---- the two ways to run it, as the page's cards
const modes = computed(() => [
  {
    id: "cloud" as Mode,
    icon: "mdi-cloud-outline",
    color: "#818cf8",
    title: t("toolsAi.cloudTitle"),
    tag: appPro.value ? t("toolsAi.cloudTag") : t("toolsAi.cloudTagPreview"),
    pros: [
      t("toolsAi.cloudPro1"),
      t("toolsAi.cloudPro2"),
      t("toolsAi.cloudPro3"),
      // The preview reads a quarter of what the full report does.
      appPro.value ? t("toolsAi.cloudPro4") : t("toolsAi.cloudPro4Preview"),
    ],
    cons: [...(appPro.value ? [] : [t("toolsAi.cloudCon2")]), t("toolsAi.cloudCon1")],
    button: appPro.value ? t("toolsAi.cloudButton") : t("toolsAi.cloudPreviewButton"),
    unavailable: "",
  },
  {
    id: "local" as Mode,
    icon: "mdi-cellphone-lock",
    color: "#21a68d",
    title: t("toolsAi.localTitle"),
    tag: t("toolsAi.localTag"),
    pros: [t("toolsAi.localPro1"), t("toolsAi.localPro2"), t("appAi.localPro3")],
    cons: [t("appAi.localCon2"), t("toolsAi.localCon3")],
    button: t("toolsAi.localButton"),
    unavailable: onDeviceState.value === "available" ? "" : t(`appAi.local_${onDeviceState.value}`),
  },
]);

/** Exactly what the cloud would receive, so nobody has to take our word. */
const previewDigest = computed(() => {
  if (!chatMessages.value) return null;
  try {
    return buildDigest(chatMessages.value, appPro.value ? CLOUD_TRANSCRIPT_CHARS : PREVIEW_TRANSCRIPT_CHARS);
  } catch {
    return null;
  }
});
const cloudPreview = computed(() => {
  if (!previewDigest.value) return "";
  const { digest, names, anonymize } = previewDigest.value;
  return JSON.stringify({ ...digest, language: language.value, ask: askFor(names, anonymize) }, null, 2);
});

// ---- running it
const running = ref<Mode | null>(null);
const progress = ref<AiProgress | null>(null);
const report = ref<any | null>(null);
const errorKey = ref<string | null>(null);
const errorMode = ref<Mode | null>(null);
const allowance = ref<CloudAllowance | null>(null);

watch(savedReport, (saved) => (report.value = saved), { immediate: true });
watch(resetToken, () => {
  report.value = null;
  errorKey.value = null;
  window.scrollTo({ top: 0 });
});
// Pro: today's cloud allowance, so the limit is no surprise.
watch(
  appPro,
  async (pro) => {
    if (!pro) return (allowance.value = null);
    try {
      allowance.value = await getCloudAllowance();
    } catch {
      // Shown after the first reading instead.
    }
  },
  { immediate: true },
);

// The coach writes from the reader's side: who they said they are.
const coachMe = ref<string | null>(null);
watch(report, (shown) => (coachMe.value = shown?.me ?? null), { immediate: true });
// Asked above the coach, as the site asks it at the top of its page: here the
// report replaces the form, and reply help needs to know whose side it is.
const coachNeedsMe = computed(() => !coachMe.value && people.value.length > 1);
// The coach's conversation is kept with the reading (shims/library.ts).
watch(keptCoach, (kept) => {
  if (!report.value || !kept || kept.summary !== report.value.insights?.summary) return;
  report.value = { ...report.value, coach: kept.turns };
  native("report", JSON.stringify(report.value));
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

const unlock = () => native("unlock", true);
const tryCloud = () => {
  report.value = null;
  window.scrollTo({ top: 0 });
};

/** The cloud's error codes the page has words for; the rest is "cloud". */
const CLOUD_ERRORS = ["not_subscribed", "daily_limit", "preview_used", "preview_cap", "offline", "no_messages"];

async function run(mode: Mode) {
  if (!chatMessages.value || running.value) return;
  running.value = mode;
  progress.value = null;
  errorKey.value = null;
  errorMode.value = mode;
  native("busy", true);
  const preview = mode === "cloud" && !appPro.value;
  try {
    const {
      digest,
      names,
      anonymize,
      messages: anonymized,
      counts,
    } = buildDigest(
      chatMessages.value,
      preview ? PREVIEW_TRANSCRIPT_CHARS : mode === "cloud" ? CLOUD_TRANSCRIPT_CHARS : localTranscriptChars(APPLE),
    );
    if (!digest.totalMessages) throw new Error("no_messages");
    const ask = askFor(names, anonymize);
    let insights;
    let locked = null;
    let read = countLines(digest.transcript);
    let parts = 1;
    if (mode === "cloud") {
      const cloud = await analyzeInCloud(null, null, digest, language.value, ask);
      insights = cloud.insights;
      locked = cloud.locked;
      if (cloud.allowance) allowance.value = cloud.allowance;
    } else {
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
      insights = local.insights;
      read = local.parts.reduce((sum, part) => sum + countLines(part), 0);
      parts = local.parts.length;
    }
    const made = {
      kind: "ai",
      version: 1,
      insights: tidyInsights(restoreNames(insights, names)),
      question: askedQuestion.value,
      asked: { preset: askedPreset.value, toReader: !!ask?.me },
      ranOn: mode,
      locked,
      coverage: { total: digest.totalMessages, from: digest.firstDate, to: digest.lastDate, read, parts },
      // The app's own: for the coach when the chat is opened again.
      me: me.value,
      background: background.value.trim() || undefined,
    };
    keptCoach.value = null;
    report.value = made;
    native("report", JSON.stringify(made));
    await nextTick();
    // "What should I reply?": straight to the coach, as the site does.
    if (mode === "cloud" && coachFirst.value) {
      document.getElementById(coachNeedsMe.value ? "ai-coach-me" : "ai-coach")?.scrollIntoView({ behavior: "smooth" });
    } else {
      window.scrollTo({ top: 0 });
    }
  } catch (error: any) {
    const message = String(error?.message ?? error);
    if (mode === "cloud") {
      errorKey.value = CLOUD_ERRORS.includes(message) ? message : "cloud";
      if (message === "preview_used" || message === "daily_limit") allowance.value = allowance.value && { ...allowance.value, remaining: 0 };
    } else {
      // The app says what went wrong, in its words: the site's mention its
      // cloud AI and browsers.
      const key = ["local_invalid", "no_messages"].includes(message) ? message : localErrorKey(message);
      native("failed", { key, message });
    }
  } finally {
    running.value = null;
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

/* ---- copied from pages/tools/ai-chat-analyzer.vue's styles (WEB_VERSION) ---- */
.mode-grid {
  display: grid;
  gap: 1.25rem;
  text-align: left;
}

.mode-card {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  background: #fff;
  border-radius: 20px;
  padding: 1.4rem;
  box-shadow: 0 4px 22px rgba(0, 0, 0, 0.06);
  border: 2px solid transparent;

  &--featured {
    border-color: rgba(129, 140, 248, 0.5);
  }

  &--alt {
    box-shadow: none;
    border: 1px solid rgba(29, 29, 31, 0.12);
    gap: 0.8rem;

    .mode-card__title {
      font-size: 1.1rem;
    }

    .mode-card__list li {
      font-size: 0.92rem;
    }
  }

  &__head {
    display: flex;
    gap: 0.8rem;
    align-items: center;
  }

  &__title {
    font-size: 1.25rem;
    font-weight: 700;
    color: #1d1d1f;
    margin: 0;
  }

  &__tag {
    font-size: 0.72rem;
    color: rgba(29, 29, 31, 0.55);
  }

  &__list {
    list-style: none;
    padding: 0;
    margin: 0;
    display: grid;
    gap: 0.55rem;
    flex: 1;

    li {
      display: flex;
      gap: 0.5rem;
      align-items: flex-start;
      color: #1d1d1f;
      line-height: 1.4;
    }

    // The app's v-icon is a flex item: keep it its size next to long lines.
    .v-icon {
      flex-shrink: 0;
      margin-top: 0.1rem;
    }
  }

  &__con {
    color: rgba(29, 29, 31, 0.65) !important;
  }

  &__btn {
    border: 0;
    background: #1d1d1f;
    color: #fff;
    font-weight: 600;
    border-radius: 100px;
    padding: 0.8rem 1.4rem;

    &:disabled {
      opacity: 0.5;
    }

    &--secondary {
      background: #fff;
      color: #1d1d1f;
      border: 1px solid rgba(29, 29, 31, 0.25);
    }
  }

  &__link {
    align-self: center;
    font-weight: 600;
    color: #4f46e5;
    text-decoration: underline;
    text-underline-offset: 3px;
  }

  &__allowance {
    font-size: 0.85rem;
    font-weight: 600;
    color: #4f46e5;
    margin: 0;
  }

  &__note,
  &__fineprint {
    font-size: 0.82rem;
    color: rgba(29, 29, 31, 0.6);
    margin: 0;
  }
}

.sent-preview {
  margin-top: 1.5rem;
  text-align: left;

  summary {
    cursor: pointer;
    font-weight: 600;
  }

  p {
    font-size: 0.88rem;
    color: rgba(29, 29, 31, 0.75);
  }

  pre {
    max-height: 320px;
    overflow: auto;
    background: #fff;
    border-radius: 12px;
    padding: 1rem;
    font-size: 0.75rem;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }
}

.ai-error {
  margin: 0;
  color: #c53030;
  display: flex;
  gap: 0.4rem;
  align-items: flex-start;
}
/* ---- end of copy ---- */

.intro {
  margin: 0 0 1rem;
  font-size: 1rem;
  line-height: 1.45;
  color: rgba(29, 29, 31, 0.8);
}
.unlock {
  width: 100%;
  margin-top: 1rem;
}
.coach-me {
  margin-top: 1.5rem;
}
.try-cloud {
  width: 100%;
  margin-top: 1.5rem;
}
</style>
