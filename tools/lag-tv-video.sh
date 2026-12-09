#!/usr/bin/env bash
# lag-tv-video.sh – gjør en mobilvideo om til en TV-vennlig MP4 for Nils-kortet,
# og henter ut et stillbilde (plakat).
#
# Bruk:
#   tools/lag-tv-video.sh <mobilvideo> <navn> [plakat-sekund]
#
# Eksempel:
#   tools/lag-tv-video.sh ~/DCIM/VID_20261224.mp4 nils-2 3
#   -> media/nils-2.mp4  og  media/nils-2-poster.jpg
#
# Legg deretter til i index.html under «NILS-VIDEOER (spilleliste)»:
#   { src: "media/nils-2.mp4", poster: "media/nils-2-poster.jpg", title: "Nils og Buddy" }
#
# Format: H.264 (High, nivå 4.1), yuv420p, maks 1920x1080 (beholder sideforhold,
# partallsmål), 24–30 fps, ca. 3 Mbit/s video, AAC 128 kbit stereo, faststart.

set -euo pipefail

if [ $# -lt 2 ]; then
  sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
fi

IN="$1"
NAME="$2"
POSTER_AT="${3:-2}"

if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1; then
  echo "ffmpeg/ffprobe mangler. Installer med: sudo apt-get install -y ffmpeg" >&2
  exit 1
fi
if [ ! -f "$IN" ]; then
  echo "Finner ikke fila: $IN" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MEDIA_DIR="$(cd "$SCRIPT_DIR/.." && pwd)/media"
mkdir -p "$MEDIA_DIR"
OUT="$MEDIA_DIR/$NAME.mp4"
POSTER="$MEDIA_DIR/$NAME-poster.jpg"

if [ -e "$OUT" ] || [ -e "$POSTER" ]; then
  echo "Finnes allerede: $OUT eller $POSTER – velg et annet navn." >&2
  exit 1
fi

# Skaler ned til maks 1920x1080 (liggende) eller 1080x1920 (stående), aldri opp.
SCALE="scale=w='if(gt(iw,ih),min(1920,iw),min(1080,iw))':h='if(gt(iw,ih),min(1080,ih),min(1920,ih))':force_original_aspect_ratio=decrease,scale=trunc(iw/2)*2:trunc(ih/2)*2"

HAS_AUDIO="$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 "$IN" || true)"

AUDIO_ARGS=()
if [ -n "$HAS_AUDIO" ]; then
  AUDIO_ARGS=(-map 0:a:0 -c:a aac -b:a 128k -ac 2 -ar 48000)
else
  AUDIO_ARGS=(-an)
  echo "Merk: ingen lydspor i kildefila – lager video uten lyd."
fi

ffmpeg -hide_banner -v warning -y -i "$IN" \
  -map 0:v:0 "${AUDIO_ARGS[@]}" \
  -vf "$SCALE" \
  -c:v libx264 -profile:v high -level 4.1 -pix_fmt yuv420p \
  -b:v 3000k -maxrate 4000k -bufsize 6000k \
  -movflags +faststart \
  "$OUT"

# Plakat: ett bilde ved POSTER_AT sekunder (standard 2 s).
DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")"
if awk "BEGIN{exit !($POSTER_AT >= $DUR)}"; then POSTER_AT=0; fi
ffmpeg -hide_banner -v warning -y -ss "$POSTER_AT" -i "$OUT" -frames:v 1 -q:v 3 "$POSTER"

echo
echo "Ferdig:"
ls -l "$OUT" "$POSTER" | awk '{print "  " $5 " bytes  " $9}'
ffprobe -v error -show_entries format=duration:stream=codec_type,codec_name,profile,width,height -of compact "$OUT"
echo
echo "Legg til i index.html (NILS-VIDEOER):"
echo "  { src: \"media/$NAME.mp4\", poster: \"media/$NAME-poster.jpg\", title: \"Nils på Hotell Nyheim\" }"
