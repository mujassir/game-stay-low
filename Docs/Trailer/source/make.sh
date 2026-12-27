#!/bin/bash
# Makes the trailer. Usage: make.sh [video file]   or, for single pictures: make.sh --stills 0.8,30 <folder>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../../.." && pwd)
CHROME=${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}; PORT=${PORT:-8793}
FRAMES=1954; WORKERS=6
B=$(mktemp -d); PIDS=()
cleanup() { for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null || true; done; wait 2>/dev/null || true; rm -rf "$B"; }
trap cleanup EXIT
mkdir -p "$B/web/icons" "$B/frames"
cp -R "$HERE"/{film.js,sim.js,render.html,demo} "$B/web/"
cp "$REPO"/Docs/home-redesign/icons/{arcade,map}.svg "$B/web/icons/"
cp "$REPO"/android-native/app/src/main/res/font/archivo_{display,heavy}.ttf "$B/web/"
node "$HERE/server.js" "$B" "$PORT" & PIDS+=($!)
sleep 0.5; kill -0 "${PIDS[0]}" || { echo "Port $PORT is in use. Try PORT=8799 $0"; exit 1; }

IDS=()
render() { # name, query
  "$CHROME" --headless=new --user-data-dir="$B/chrome-$1" --enable-logging=stderr "http://localhost:$PORT/render.html?id=$1&$2" > "$B/log-$1" 2>&1 & PIDS+=($!); IDS+=("$1")
}
finish() {
  for _ in $(seq 240); do
    left=0; for i in "${IDS[@]}"; do [ -f "$B/done-$i" ] || left=1; done
    [ $left = 0 ] && return 0
    grep -h CONSOLE "$B"/log-* && { echo "The page had an error."; exit 1; }
    sleep 0.5
  done
  echo "Rendering took too long."; exit 1
}
if [ "${1:-}" = --stills ]; then
  render still "only=$2"; finish; mkdir -p "$3"; cp "$B"/frames/*.jpg "$3/"; echo "Pictures are in $3"; exit
fi
OUT=${1:-$HERE/../stay-low-trailer.mp4}
for i in $(seq 0 $((WORKERS - 1))); do render "w$i" "from=$((FRAMES * i / WORKERS))&to=$((FRAMES * (i + 1) / WORKERS))"; done
render audio "audio=1"
for n in bgm_menu sfx_pickup sfx_burst; do ffmpeg -v error -y -i "$REPO/StayLow/Resources/Audio/$n.m4a" -ac 2 -ar 48000 -f f32le "$B/$n.f32"; done
finish
python3 "$HERE/mix.py" "$B"
ffmpeg -v error -y -f f32le -ar 48000 -ac 2 -i "$B/mix.f32" -af "loudnorm=I=-14:TP=-1.5:LRA=11" -ar 48000 "$B/mix.wav"
ffmpeg -v error -y -framerate 60 -i "$B/frames/f%05d.jpg" -i "$B/mix.wav" -vf "scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p" \
  -c:v libx264 -preset medium -crf 18 -profile:v high -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -shortest -movflags +faststart "$B/out.mp4"
mv "$B/out.mp4" "$OUT"; echo "Made $OUT"
