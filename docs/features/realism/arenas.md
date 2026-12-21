# Stage H · Arena surfaces and light

The four outdoor and industrial maps use the Bio-Vault presentation switch.
Default play and `--realism` enable the dressing. `--legacy-presentation`
always wins. The rifle study alone uses legacy scenery. Dedicated and headless
matches skip the new presentation nodes.

- **Sector 7** shapes a separate copy of the weather tile around eight drain
  grates. The sky and smoke retain the original noise. The ramp seams follow
  the 26° slab, with chipped paint, wet shoulders and debris at the pier feet.
- **Foundry 09** adds heat ripples inside the west stream's existing mesh.
  The carriage collects soot and the gallery rails have bright wear at hand
  height. Two short-range, shadowless amber lights beneath the bath rims
  affect layer 2 only. Existing bath shadows and quality controls still apply.
- **Deadlock** pairs wheel marks at the convoy's axle width with six expansion
  joints, rust streaks, wet barrier caps and paired lights on the far quays.
- **Switchyard** keeps Mail and Service in their original positions. Look
  for a single set of ochre inspection bars at A and a double set at B.
  Both approaches have the same clips, fasteners, ballast and grease marks.

All parts are procedural. Each map adds two or three opaque MultiMeshes.
The builder uses private seeded randomness, no frame loop, no shadow casters
and no screen texture. Patrol waypoints are the navigation contract here.
No player, network, collision, pickup or smoke code changes.

## Repeatable checks

Use Godot 4.7.2 with an imported checkout and `GODOT` pointing to its executable.
Run from the project root. Keep the capture window unobscured and run each
mode alone. Remove the graphical invocation for a headless-only check.

```bash
set -eu
out="$(mktemp -d)"
echo "$out"
for mode in realism legacy-presentation; do
  export HOME="$(mktemp -d)"
  export CFFIXED_USER_HOME="$HOME"
  export ARENA_OUT="$out/headless-$mode"
  mkdir -p "$ARENA_OUT"
  "$GODOT" --headless -s tests/test_realism_arenas.gd -- "--$mode"
  export ARENA_OUT="$out/$mode"
  mkdir -p "$ARENA_OUT"
  python3 -c 'import subprocess,sys; subprocess.run(sys.argv[1:],timeout=140,check=True)' \
    "$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
    --fixed-fps 60 --quit-after 5100 -s tests/test_realism_arenas.gd -- "--$mode" \
    >"$ARENA_OUT/log" 2>&1
  grep 'Arena details PASS' "$ARENA_OUT/log"
done
for prefix in '' headless-; do
  for f in "$out/${prefix}realism/"*.txt; do
    cmp "$f" "$out/${prefix}legacy-presentation/${f##*/}"
  done
done
for mode in realism legacy-presentation; do
  grep '^CAPTURE ' "$out/$mode/log" >"$out/$mode/frames"
done
cmp "$out/realism/frames" "$out/legacy-presentation/frames"
```

The test checks that only legacy has continuous ramp stripes and all four
realism shoulders leave gaps. It compares static and pickup shape bounds and transforms, spawn and
pickup definitions, bot routes and map labels. It raycasts eight clear lanes
and checks smoke blocking and removal. Each graphical pass records 18 player
camera views plus four smoke views. Inspect the tunnel, catwalks, both gallery
levels, the long lane and the mirrored arrows. Check the orange enemy diamond
against the clear and obscured views. Set `ARENA_ONLY=deadlock_bridge` to
repeat just that map.

Each mode runs two moves per route, each covering half a metre over 60 frames
after 14 settling frames. The test asserts 148 frames per route and 90 more
for smoke. The first legacy move warms up the scene. In realism the first
move hides the batches and bounce lights while keeping the same weapon,
road texture and pour shader. The legacy process restores all three of those
as well. Logged median and p95 are wall-clock intervals between rendered
frames. The fixed step controls simulation only. Vsync limits these samples
to a check for missed frames on this display.
