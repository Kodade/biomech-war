#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
out="${1:-/tmp/bmw-stage-a}"
mkdir -p "$out"
modes=(realism study baseline)
if [ "${2:-}" = --clean ]; then modes=(baseline study realism); fi
for mode in "${modes[@]}"; do
  export RIFLE_OUT="$out/$mode"
  mkdir -p "$RIFLE_OUT"
  flag=--legacy-presentation
  if [ "$mode" = study ]; then flag=--rifle-study; fi
  if [ "$mode" = realism ]; then flag=""; fi  # Exercise the shipping default.
  (
    export HOME="$(mktemp -d)"
    export CFFIXED_USER_HOME="$HOME"
    trap 'rm -rf "$HOME"' EXIT
    python3 -c 'import subprocess,sys
subprocess.run(sys.argv[1:],timeout=150,check=True)' "${GODOT:-godot}" \
      --write-movie "$RIFLE_OUT/game.avi" --resolution 1280x720 --audio-driver Dummy \
      --fixed-fps 60 --quit-after 1300 -s tools/rifle_walk.gd -- ${flag:+"$flag"} "${2:-}" \
      >"$RIFLE_OUT/run.log" 2>&1
  )
  if grep -E "SCRIPT ERROR|ERROR:" "$RIFLE_OUT/run.log"; then exit 1; fi
  grep 'Rifle walk true' "$RIFLE_OUT/run.log"
  start=$(awk '/^Route start / {print $3 / 60}' "$RIFLE_OUT/run.log")
  ffmpeg -loglevel error -y -framerate 30 -i "$RIFLE_OUT/%03d.jpg" \
    -ss "$start" -i "$RIFLE_OUT/game.avi" -map 0:v -map 1:a -c:a aac -t 15 \
    -pix_fmt yuv420p -c:v libx264 -crf 16 "$out/$mode.mp4"
done
python3 tools/check_rifle_walk.py "$out" > "$out/projections.txt"
cat "$out/projections.txt"
magick montage "$out"/{baseline,study,realism}/{194,204,208,213,223}.jpg \
  -crop 660x410+565+310 -tile 5x3 -geometry +1+1 "$out/silhouettes.png"
