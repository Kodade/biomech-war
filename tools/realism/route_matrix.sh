#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../.."
out="${1:-/tmp/bmw-stage-d-route}/matrix"
capture() (
  export ROUTE_FOV="$1" RIFLE_OUT="$out/$1-$2${3:-}"
  mkdir -p "$RIFLE_OUT"
  export HOME="$(mktemp -d)"
  export CFFIXED_USER_HOME="$HOME"
  trap 'rm -rf "$HOME"' EXIT
  python3 -c 'import subprocess,sys
subprocess.run(sys.argv[1:],timeout=150,check=True)' "${GODOT:-godot}" \
    --resolution "$2" --audio-driver Dummy --fixed-fps 60 --quit-after 1300 \
    -s tools/rifle_walk.gd -- --realism --matrix "${3:-}" >"$RIFLE_OUT/run.log" 2>&1
  if grep -E "SCRIPT ERROR|ERROR:" "$RIFLE_OUT/run.log"; then exit 1; fi
  grep 'Rifle walk true' "$RIFLE_OUT/run.log"
)
if [ "$#" -gt 1 ]; then
  # Repeat one interrupted cell before validating the whole matrix.
  capture "$2" "$3" "${4:-}"
else
  for size in 1680x720 1152x720 1280x720; do
    for fov in 60 78 110; do capture "$fov" "$size"; done
  done
  capture 78 1280x720 --fast
  capture 78 1280x720 --still
  capture 78 1280x720 --no-filter
fi
python3 tools/check_rifle_walk.py "$out" --matrix > "$out/results.txt"
cat "$out/results.txt"
# Each row shows aim, release, crossing, seating, wall and crouch.
magick montage "$out"/{60,78,110}-{1280,1152,1680}x720/{250,389,411,434,664,704}.jpg \
  -tile 6x9 -geometry 420x180+1+1 -background black "$out/readability.jpg"
