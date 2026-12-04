#!/bin/sh
# The app on an iOS Simulator, without signing: build, install, launch,
# import a chat, run the UI smoke tests, take a screenshot. Used by agents
# (Claude) and people alike; see docs/SIMULATOR.md.
#
#   scripts/sim.sh build                 # WebEmbed + xcodegen + xcodebuild
#   scripts/sim.sh run                   # build, install, launch
#   scripts/sim.sh import <chat.txt|zip> # into the app, as the share sheet would
#   scripts/sim.sh test                  # UI smoke tests; screenshots exported
#   scripts/sim.sh screenshot [file]
#
# SIM_DEVICE picks the simulator (a name or UDID); by default a booted
# iPhone, else the first iPhone on the newest iOS runtime.
set -eu
cd "$(dirname "$0")/.."

DERIVED=build/DerivedData
APP="$DERIVED/Build/Products/Debug-iphonesimulator/WhatsAnalyze.app"
BUNDLE_ID=$(sed -n 's/^APP_BUNDLE_ID *= *//p' Config/App.xcconfig | head -1)
OUT=${SIM_OUT:-build/sim}

device() {
  xcrun simctl list devices available -j | python3 -c '
import json, os, re, sys
wanted = os.environ.get("SIM_DEVICE", "")
devices = []
for runtime, items in json.load(sys.stdin)["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)(.*)$", runtime)
    if not m:
        continue
    for d in items:
        # Device-specific runtimes (iOS-27-2-iPhone19-4) after the plain ones.
        devices.append(((int(m.group(1)), int(m.group(2)), m.group(3) == ""), d))
devices.sort(key=lambda x: x[0], reverse=True)
for _, d in devices:
    if wanted and wanted in (d["udid"], d["name"]):
        print(d["udid"]); sys.exit()
if wanted:
    sys.exit("no simulator called " + wanted)
iphones = [d for _, d in devices if d["name"].startswith("iPhone ")]
booted = [d for d in iphones if d["state"] == "Booted"]
print((booted or iphones)[0]["udid"])'
}

boot() {
  UDID=$(device)
  xcrun simctl boot "$UDID" 2>/dev/null || true
  xcrun simctl bootstatus "$UDID" -b >/dev/null
}

build() {
  if [ ! -f App/Resources/WebEmbed/pdf.html ] || [ "${SIM_REBUILD_WEB:-}" = 1 ]; then
    (cd WebEmbed && npm ci --no-audit --no-fund && npm run build)
  fi
  xcodegen generate --quiet
  boot
  set -o pipefail 2>/dev/null || true
  xcodebuild build-for-testing \
    -project WhatsAnalyze.xcodeproj -scheme WhatsAnalyze \
    -destination "id=$UDID" -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO | xcbeautify --quiet
}

install() {
  boot
  xcrun simctl install "$UDID" "$APP"
}

launch() {
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE_ID"
}

# Puts the chat where the share extension puts one (AppGroup.inbox:
# <container>/Inbox/<id>/<name>.txt); the app takes it in when it becomes
# active. An unsigned build has no App Group, and then the app uses its own
# Application Support folder instead, so that is where it goes then.
import_chat() {
  [ -f "$1" ] || { echo "no such file: $1" >&2; exit 1; }
  install
  CONTAINER=$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" "group.$BUNDLE_ID" 2>/dev/null) ||
    CONTAINER="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)/Library/Application Support"
  ITEM="$CONTAINER/Inbox/$(uuidgen)"
  mkdir -p "$ITEM"
  cp "$1" "$ITEM/"
  launch
  echo "imported $(basename "$1") → $ITEM"
}

screenshot() {
  boot
  FILE=${1:-$OUT/screenshot-$(date +%H%M%S).png}
  mkdir -p "$(dirname "$FILE")"
  xcrun simctl io "$UDID" screenshot "$FILE" >/dev/null && echo "$FILE"
}

test_app() {
  build
  RESULT="$OUT/SmokeTests.xcresult"
  rm -rf "$RESULT" "$OUT/screenshots"
  mkdir -p "$OUT"
  # A fresh install, so the test starts from the empty library.
  xcrun simctl uninstall "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  STATUS=0
  xcodebuild test-without-building \
    -project WhatsAnalyze.xcodeproj -scheme WhatsAnalyze \
    -destination "id=$UDID" -derivedDataPath "$DERIVED" \
    -resultBundlePath "$RESULT" | xcbeautify --quiet || STATUS=$?
  xcrun xcresulttool export attachments --path "$RESULT" \
    --output-path "$OUT/screenshots" >/dev/null 2>&1 &&
    echo "screenshots: $OUT/screenshots (manifest.json names them)"
  return $STATUS
}

case "${1:-}" in
  build) build ;;
  run) build && install && launch ;;
  import) shift; import_chat "$1" ;;
  test) test_app ;;
  screenshot) shift; screenshot "${1:-}" ;;
  device) device ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
