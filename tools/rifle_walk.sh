#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
out="${1:-/tmp/bmw-stage-a}"
mkdir -p "$out"
for mode in study baseline; do
  export RIFLE_OUT="$out/$mode"
  mkdir -p "$RIFLE_OUT"
  export HOME="$(mktemp -d)"
  export CFFIXED_USER_HOME="$HOME"
  flag=--baseline
  if [ "$mode" = study ]; then flag=--rifle-study; fi
  python3 -c 'import subprocess,sys
subprocess.run(sys.argv[1:],timeout=150,check=True)' "${GODOT:-godot}" \
    --resolution 1280x720 --audio-driver Dummy --fixed-fps 60 --quit-after 1300 \
    -s tools/rifle_walk.gd -- "$flag" "${2:-}" >"$RIFLE_OUT/run.log" 2>&1
  if grep -E "SCRIPT ERROR|ERROR:" "$RIFLE_OUT/run.log"; then exit 1; fi
  grep 'Rifle walk true' "$RIFLE_OUT/run.log"
  ffmpeg -loglevel error -y -framerate 30 -i "$RIFLE_OUT/%03d.jpg" -frames:v 450 \
    -pix_fmt yuv420p -c:v libx264 -crf 16 "$out/$mode.mp4"
done
python3 tools/check_rifle_walk.py "$out" > "$out/projections.txt"
cat "$out/projections.txt"
# Original camera pixels at grip, clearance, fetch, insertion and return.
magick montage "$out"/{baseline,study}/{194,204,208,213,223}.jpg \
  -crop 660x410+565+310 -tile 5x2 -geometry +1+1 "$out/silhouettes.png"
