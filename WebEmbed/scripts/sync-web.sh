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

# PDF: what ChatPdfTool.vue uses, with the analysis cards it captures
# (components/pdf/AnalyticsCapture.vue). Wrapped: the story player and its slides
# (what pages/wrapped/results.vue mounts), the parser and the stores.
# Analytics: the cards components/charts/Results.vue shows (it is copied too,
# as the reference for src/AnalyticsApp.vue, but not followed: its download,
# AI and chat-viewer parts are website only).
entries="utils/pdf/chatPdf.ts components/pdf/AnalyticsCapture.vue utils/pdf/chatLabels.ts utils/pdf/chatDesign.ts utils/pdf/chatStyles.ts \
utils/transformChatData.js utils/systemMessages.js utils/translations.js utils/wrapped/translations.js utils/pricing.ts \
components/wrapped/StoryCarousel.vue $(cd "$web" && ls components/wrapped/Stories/*.vue) \
utils/wrapped/parsing/index.ts stores/wrapped/stats.ts composables/useWrappedStory.ts utils/wrapped/story.ts \
components/charts/Card.vue components/charts/LineChart.vue components/charts/TextStats.vue \
components/highlights/Section.vue components/charts/FunFacts.vue components/GroupOthers.vue \
components/charts/DonughtChart.vue components/charts/BarChart.vue components/charts/RadarChart.vue \
components/charts/WordCloud.vue components/charts/EmojiCloud.vue components/Share.vue \
assets/tailwind.css assets/_theme-variables.scss assets/variables.scss tailwind.config.mjs"

rm -rf "$here/web"
mkdir -p "$here/web"
files=$(node "$here/scripts/closure.mjs" "$web" $entries | awk '/^FILES|^ASSETS/{on=1;next} /^EXTERNAL/{on=0} on{print $1}')
for file in $files scripts/build-twemoji-sprite.mjs components/charts/Results.vue; do
  mkdir -p "$here/web/$(dirname "$file")"
  cp "$web/$file" "$here/web/$file"
done
(cd "$web" && git log -1 --format='%H %cs %s') > "$here/WEB_VERSION"
echo "Copied $(echo $files | wc -w) files from $(cat "$here/WEB_VERSION")"
