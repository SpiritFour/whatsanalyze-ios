#!/bin/sh
# Cuts the export guide's media from one screen recording of the export,
# made on a real iPhone with a dummy chat (never a real person's chat):
# the silent loop at the top of the guide, and one cropped, highlighted
# screenshot per step. See App/Features/Library/ExportGuideMedia.swift.
#
#   scripts/export-guide-media.sh video <recording> <start> <end>
#       → App/Resources/ExportGuide/export-guide.mp4
#         (no audio, 600 px wide, 30 fps, H.264, starts playing at once)
#   scripts/export-guide-media.sh step <n> <recording|image> <time|-> <crop> [<ring>]
#       → Assets.xcassets/ExportGuide/export-step-<n>.imageset (a JPEG,
#         1000 px wide). The source is the recording at <time>, or a still
#         (.jpg/.png) already cut from it, with "-" for the time.
#         <crop> and <ring> are WxH+X+Y in the source's pixels; the ring,
#         a teal rounded rectangle, marks what to tap. Step 5 is the
#         "saved" confirmation shown after the four steps.
#
# A loop that is already cut (H.264, no audio track, faststart) can simply be
# copied to App/Resources/ExportGuide/export-guide.mp4.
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
  case "$REC" in
    *.jpg|*.jpeg|*.png|*.JPG|*.JPEG|*.PNG) magick "$REC" "$FRAME" ;;
    *) ffmpeg -loglevel error -y -ss "$TIME" -i "$REC" -frames:v 1 "$FRAME" ;;
  esac
  if [ -n "$RING" ]; then
    # WxH+X+Y → the rectangle's corners, 6 px outside the target.
    set -- $(echo "$RING" | sed 's/[x+]/ /g')
    X0=$(( $3 - 6 )) Y0=$(( $4 - 6 )) X1=$(( $3 + $1 + 6 )) Y1=$(( $4 + $2 + 6 ))
    magick "$FRAME" -fill none -stroke "$ACCENT" -strokewidth 8 \
      -draw "roundrectangle $X0,$Y0 $X1,$Y1 24,24" "$FRAME"
  fi
  rm -f "$SET"/export-step-$N.*
  magick "$FRAME" -crop "$CROP" +repage -resize '1000x>' -strip -quality 85 "$SET/export-step-$N.jpg"
  rm -rf "$TMP"
  cat > "$SET/Contents.json" <<EOF
{
  "images" : [
    {
      "filename" : "export-step-$N.jpg",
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
  ls -lh "$SET/export-step-$N.jpg"
}

case "${1:-}" in
  video) shift; video "$@" ;;
  step) shift; step "$@" ;;
  *) sed -n '2,21p' "$0"; exit 1 ;;
esac
