#!/bin/sh
# Cuts the export guide's media from one screen recording of the export,
# made on a real iPhone with a dummy chat (never a real person's chat):
# the silent loop at the top of the guide, and one cropped, highlighted
# screenshot per step. See App/Features/Library/ExportGuideMedia.swift.
#
#   scripts/export-guide-media.sh video <recording> <start> <end>
#       → App/Resources/ExportGuide/export-guide.mp4
#         (no audio, 600 px wide, 30 fps, H.264, starts playing at once)
#   scripts/export-guide-media.sh step <n> <recording> <time> <crop> [<ring>]
#       → Assets.xcassets/ExportGuide/export-step-<n>.imageset
#         <crop> and <ring> are WxH+X+Y in the recording's pixels; the ring,
#         a teal rounded rectangle, marks what to tap.
#
# Times are seconds (12.4) or ffmpeg times (00:00:12.4). Needs ffmpeg and
# ImageMagick (brew install ffmpeg imagemagick).
set -eu
cd "$(dirname "$0")/.."

ACCENT="#21a68d"
ASSETS=App/Resources/Assets.xcassets/ExportGuide

video() {
  [ -f "$1" ] || { echo "no such file: $1" >&2; exit 1; }
  mkdir -p App/Resources/ExportGuide
  ffmpeg -loglevel error -y -ss "$2" -to "$3" -i "$1" -an \
    -vf "scale=600:-2:flags=lanczos,fps=30,format=yuv420p" \
    -c:v libx264 -profile:v high -crf 26 -preset slow -movflags +faststart \
    App/Resources/ExportGuide/export-guide.mp4
  ls -lh App/Resources/ExportGuide/export-guide.mp4
}

step() {
  N=$1 REC=$2 TIME=$3 CROP=$4 RING=${5:-}
  [ -f "$REC" ] || { echo "no such file: $REC" >&2; exit 1; }
  SET="$ASSETS/export-step-$N.imageset"
  mkdir -p "$SET"
  [ -f "$ASSETS/Contents.json" ] || printf '{\n  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n' > "$ASSETS/Contents.json"
  TMP=$(mktemp -d)
  FRAME="$TMP/frame.png"
  ffmpeg -loglevel error -y -ss "$TIME" -i "$REC" -frames:v 1 "$FRAME"
  if [ -n "$RING" ]; then
    # WxH+X+Y → the rectangle's corners, 6 px outside the target.
    set -- $(echo "$RING" | sed 's/[x+]/ /g')
    X0=$(( $3 - 6 )) Y0=$(( $4 - 6 )) X1=$(( $3 + $1 + 6 )) Y1=$(( $4 + $2 + 6 ))
    magick "$FRAME" -fill none -stroke "$ACCENT" -strokewidth 8 \
      -draw "roundrectangle $X0,$Y0 $X1,$Y1 24,24" "$FRAME"
  fi
  magick "$FRAME" -crop "$CROP" +repage -strip "$SET/export-step-$N.png"
  rm -rf "$TMP"
  cat > "$SET/Contents.json" <<EOF
{
  "images" : [
    {
      "filename" : "export-step-$N.png",
      "idiom" : "universal",
      "scale" : "3x"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
EOF
  ls -lh "$SET/export-step-$N.png"
}

case "${1:-}" in
  video) shift; video "$@" ;;
  step) shift; step "$@" ;;
  *) sed -n '2,17p' "$0"; exit 1 ;;
esac
