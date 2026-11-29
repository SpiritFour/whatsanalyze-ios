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

entries="utils/pdf/chatPdf.ts utils/pdf/chatLabels.ts utils/pdf/chatDesign.ts utils/pdf/chatStyles.ts \
utils/transformChatData.js utils/systemMessages.js utils/translations.js utils/wrapped/translations.js utils/pricing.ts"

rm -rf "$here/web"
mkdir -p "$here/web"
files=$(node "$here/scripts/closure.mjs" "$web" $entries | awk '/^FILES|^ASSETS/{on=1;next} /^EXTERNAL/{on=0} on{print $1}')
for file in $files scripts/build-twemoji-sprite.mjs; do
  mkdir -p "$here/web/$(dirname "$file")"
  cp "$web/$file" "$here/web/$file"
done
(cd "$web" && git log -1 --format='%H %cs %s') > "$here/WEB_VERSION"
echo "Copied $(echo $files | wc -w) files from $(cat "$here/WEB_VERSION")"
