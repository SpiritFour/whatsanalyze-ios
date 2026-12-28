#!/bin/sh
# Copies the web app files the embed needs, verbatim, from a checkout of the
# whatsanalyze repo, and records which commit they came from.
#
#   npm run sync -- ../../whatsanalyze        (default: ../../whatsanalyze)
#
# The file list is the import closure of the entry points below, so a new
# import on the web side is picked up on the next sync.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
web=$(cd "${1:-$here/../../whatsanalyze}" && pwd)

# Tools: the tool pages themselves, shown for the app's chat (tools.html).
# Not the AI tools (they need the website's backend or a downloaded model).
tools="pages/tools/message-counter.vue pages/tools/word-counter.vue pages/tools/chat-heatmap.vue \
pages/tools/inactivity.vue pages/tools/losing-interest.vue pages/tools/always-texting-first.vue"

# AI: the site's AI page itself (ai.html), its model swapped for Apple's by
# src/ai.ts and its Firebase calls handed to the app (src/shims/firebase.ts);
# "What should I reply?", whose paste box needs no chat; and the premade
# readings of the sample chat.
ai="utils/ai/llm.worker.ts pages/tools/ai-chat-analyzer.vue pages/tools/what-to-reply.vue"

# What the app replaces with its own stand-ins (src/shims, vite.config.js):
# the website's upload box and its landing-page sections, the AI report and
# the library offer. Not copied, and neither is what only they import.
export CLOSURE_EXCEPT="components/tools/ToolDropzone.vue \
components/library/LibraryOffer.vue components/ai/AiExamples.vue \
stores/subscription.ts composables/useAiFlow.ts utils/sentry.ts \
components/landing/ChatHero.vue components/situations/what-to-reply/ReplyExample.vue \
components/landing/LandingHero.vue components/landing/LandingCards.vue components/landing/LandingSteps.vue \
components/landing/LandingFaq.vue components/landing/LandingCta.vue components/landing/LandingButton.vue \
components/landing/LandingQuotes.vue components/landing/LandingDocMock.vue"

# PDF: what ChatPdfTool.vue uses, with the analysis cards it captures
# (components/pdf/AnalyticsCapture.vue) and its live preview
# (components/tools/ChatPreview.vue). Wrapped: the story player and its slides
# (what pages/wrapped/results.vue mounts), the parser and the stores.
# Analytics: the cards components/charts/Results.vue shows (it is copied too,
# as the reference for src/AnalyticsApp.vue, but not followed: its download,
# AI and chat-viewer parts are website only).
entries="utils/pdf/chatPdf.ts utils/pdf/court.ts components/pdf/AnalyticsCapture.vue components/tools/ChatPreview.vue components/tools/CoverPreview.vue utils/pdf/emoji.ts utils/pdf/builder.ts utils/pdf/chatLabels.ts utils/pdf/chatDesign.ts utils/pdf/chatStyles.ts \
utils/transformChatData.js utils/systemMessages.js utils/translations.js utils/wrapped/translations.js utils/pricing.ts \
components/wrapped/StoryCarousel.vue $(cd "$web" && ls components/wrapped/Stories/*.vue) \
utils/wrapped/parsing/index.ts stores/wrapped/stats.ts composables/useWrappedStory.ts utils/wrapped/story.ts \
components/charts/Card.vue components/charts/LineChart.vue components/charts/TextStats.vue \
components/highlights/Section.vue components/charts/FunFacts.vue components/GroupOthers.vue \
components/charts/DonughtChart.vue components/charts/BarChart.vue components/charts/RadarChart.vue \
components/charts/WordCloud.vue components/charts/EmojiCloud.vue components/Share.vue \
components/ai/AskAiCard.vue components/charts/ResultsLenses.vue \
assets/reset.css assets/tailwind.css assets/_theme-variables.scss assets/variables.scss tailwind.config.mjs \
$tools $ai"

rm -rf "$here/web"
mkdir -p "$here/web"
files=$(node "$here/scripts/closure.mjs" "$web" $entries | awk '/^FILES|^ASSETS/{on=1;next} /^EXTERNAL/{on=0} on{print $1}')
for file in $files scripts/build-twemoji-sprite.mjs components/charts/Results.vue; do
  mkdir -p "$here/web/$(dirname "$file")"
  cp "$web/$file" "$here/web/$file"
done
# The sample chat, with the site's premade readings of it.
mkdir -p "$here/web/static" && cp -R "$web/static/sample" "$here/web/static/"
# The PDF's fonts for scripts beyond Latin (Arabic, Chinese, Hindi…).
cp -R "$web/static/pdf-fonts" "$here/web/static/"
cp "$web/static/sample/chat.txt" "$here/../App/Resources/sample-chat.txt"
(cd "$web" && git log -1 --format='%H %cs %s') > "$here/WEB_VERSION"
echo "Copied $(echo $files | wc -w) files from $(cat "$here/WEB_VERSION")"
