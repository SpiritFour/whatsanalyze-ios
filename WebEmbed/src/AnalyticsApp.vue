<template>
  <!-- As LandingSection theme="light" frames the results on the site. -->
  <div class="analytics-page">
    <div v-if="chat" class="wa-scope">
      <!-- ---- copied from components/charts/Results.vue (WEB_VERSION) ----
           Left out, as the app has its own: the download popup and the share
           link (website only), the chat viewer and PDF (their own screen in
           the app). The AI card's chips and the lenses' AI buttons link to
           the AI page, which opens the app's AI screen (shims/nuxt.ts). -->
      <div
        id="download-graphs"
        class="mx-auto flex max-w-[1080px] flex-col gap-6 md:gap-8"
      >
        <div class="flex flex-wrap items-center justify-between gap-4">
          <div class="text-4xl font-bold">
            {{ $t("homeLanding.resultsTitle") }}
          </div>
        </div>

        <!-- Right under the title: 85% of the subscription checkouts with a
             known origin start on the AI page, and this card is the way there
             from here. It used to sit under every chart, behind a scroll
             button. -->
        <LazyAiAskAiCard
          v-if="!shared && chat?.chatObject"
          :messages="chat.chatObject"
          :attachments="attachments"
          data-html2canvas-ignore
          remove-height-in-html2-canvas
        />

        <ChartsCard :title="$t('chatTimeline')" :subtitle="$t('messagesPerDay')">
          <Share
            id="chat-timeline"
            :title="$t('messagesPerDay')"
            :subtitle="$t('chatTimeline')"
          >
            <div class="h-[280px] md:h-[360px]">
              <ChartsLineChart :chartdata="chat" />
            </div>
          </Share>
        </ChartsCard>

        <ChartsTextStats :chat="chat" />

        <HighlightsSection :chat="chat" :exclude="['overview']" />

        <!-- The situation pages' answers, worked out from this chat. -->
        <LazyChartsResultsLenses
          v-if="!shared && chat?.chatObject"
          :messages="chat.chatObject"
          :attachments="attachments"
          data-html2canvas-ignore
          remove-height-in-html2-canvas
        />

        <ChartsCard title="Fun Facts">
          <Share id="fun-facts" title="Fun Facts">
            <ChartsFunFacts :chartdata="chat" />
          </Share>
        </ChartsCard>

        <GroupOthers :chat-object="chat" />

        <div class="grid gap-6 md:grid-cols-2 md:gap-8">
          <ChartsCard
            :title="$t('person')"
            :subtitle="`${$t('messagesPer')} ${$t('person')}`"
          >
            <Share
              id="messages-per-person"
              :title="`${$t('messagesPer')} ${$t('person')}`"
            >
              <div class="mx-auto max-w-[360px]">
                <ChartsDonughtChart
                  :chartdata="chat"
                  :center-label="$t('messages')"
                />
              </div>
            </Share>
          </ChartsCard>

          <ChartsCard
            :title="$t('timeOfDay')"
            :subtitle="`${$t('messagesPer')} ${$t('hour')}`"
          >
            <Share
              id="messages-per-time-of-day"
              :title="`${$t('messagesPer')} ${$t('hour')}`"
            >
              <div class="h-[300px]">
                <ChartsBarChart :chartdata="chat" data-grouping="hourly" />
              </div>
            </Share>
          </ChartsCard>
        </div>

        <div class="grid gap-6 md:grid-cols-2 md:gap-8">
          <ChartsCard
            :title="$t('month')"
            :subtitle="`${$t('messagesPer')} ${$t('month')}`"
          >
            <Share
              id="radar-month"
              :title="`${$t('messagesPer')} ${$t('month')}`"
            >
              <div class="mx-auto max-w-[420px]">
                <ChartsRadarChart :chartdata="chat" data-grouping="weekly" />
              </div>
            </Share>
          </ChartsCard>

          <ChartsCard
            :title="$t('weekday')"
            :subtitle="`${$t('messagesPer')} ${$t('weekday')}`"
          >
            <Share
              id="radar-day"
              :title="`${$t('messagesPer')} ${$t('weekday')}`"
            >
              <div class="mx-auto max-w-[420px]">
                <ChartsRadarChart :chartdata="chat" data-grouping="daily" />
              </div>
            </Share>
          </ChartsCard>
        </div>

        <ChartsCard :title="$t('wordCloud')">
          <Share id="wordcloud" :title="$t('wordCloud')">
            <ChartsWordCloud :chartdata="chat" class="h-[320px]" />
          </Share>
        </ChartsCard>

        <ChartsCard title="Emojis">
          <Share id="emojicloud" title="Emojis">
            <ChartsEmojiCloud :chartdata="chat" class="h-[260px]" />
          </Share>
        </ChartsCard>
      </div>
      <!-- ---- end of copy ---- -->
    </div>
  </div>
</template>

<script lang="ts">
import { ref } from "vue";

/** The chat on screen, a Chat from utils/transformChatData.js; set by analytics.ts. */
export const chat = ref<any>(null);
</script>

<script lang="ts" setup>
/**
 * The results page for the app: the cards of components/charts/Results.vue
 * in its order, for the chat the app opened. When the web adds, removes or
 * reorders cards there, copy the block again (see README.md).
 */

// Results.vue's props, as the app has them: never someone's shared link,
// and the app keeps no attachment files for the web code to hand over.
const shared = false;
const attachments: unknown[] = [];
</script>

<style>
/* The light section the results sit in on the site (LandingSection--light),
   in the site's font stack and ink. The navigation and tab bars are the
   app's, so the page only keeps clear of them. */
.analytics-page {
  min-height: 100vh;
  box-sizing: border-box;
  padding: 20px 16px calc(32px + env(safe-area-inset-bottom, 0px));
  background: #f5f5f7;
  color: #1d1d1f;
  font-family: -apple-system, system-ui, "Segoe UI", Roboto, sans-serif;
  -webkit-font-smoothing: antialiased;
  -webkit-text-size-adjust: 100%;
}
/* In the app's own scrolling screen: as tall as the content, no more. */
.app-auto-height .analytics-page {
  min-height: 0;
  padding-bottom: 32px;
}
.analytics-page *,
.analytics-page *::before,
.analytics-page *::after {
  box-sizing: border-box;
}
/* A tap leaves :hover on what was tapped in iOS WebKit. On the site the AI
   chips leave the page; in the app the page stays behind the AI screen, and
   back from it the tapped chip looked picked (as a lens chip did once closed
   again), and a lens's AI button stayed in its darker hover green. Only an
   open lens's chip is dark. Website class names, from
   AskAiCard.vue and ResultsLenses.vue. */
@media (hover: none) {
  .analytics-page .ask-ai__chip:hover,
  .analytics-page .lenses__chip:hover:not(.lenses__chip--on) {
    background: #fff !important;
    color: #1d1d1f !important;
  }
  .analytics-page .lenses__ai:hover {
    background: #21a68d !important;
  }
}
</style>
