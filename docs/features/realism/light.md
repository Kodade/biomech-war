# Stage D · Bio-Vault light

Bio-Vault lighting is on by default. The rack dressing is map-local. Local equipment on either
imported arm rig trades the two general blue keys and flashlight
spill for the existing rack spots and cool Vault fixtures. The same camera
fill drops from 2.8 to 0.68. Falling back to a procedural model restores the original masks and
fill. Foundry also adds two local [bath lights](arenas.md). The pair stays shadowless.

The six patch panels, screws and dust use three MultiMeshes. One opaque
mesh adds four small wet patches along the drains, leaving two metres clear
between them. The original spill remains. There are no extra lights, probes,
shadow maps, screen passes, collision shapes or per-frame room queries.

## Activation contract

The room, rifle factory and procedural pose use the same mode in
`rollout.gd`. Pass game switches after Godot’s `--` separator.

- No switch or `--realism` enables the imported pair, room details, [world models](world.md), [arena surfaces](arenas.md) and [impact effects](impacts.md).
- `--rifle-study` alone selects the procedural Stage A pose and original room.
  Explicit `--realism` takes precedence over the study.
- `--legacy-presentation` always restores the ordinary pose, original room and previous world models,
  regardless of switch order. It also disables the new arena details and case sounds. Both modes isolate impact randomness.

Missing or invalid assets and unsupported characters retain the ordinary weapon
and fill. Room details are independent of the local loadout.

## Focused verification

Use a disposable imported checkout and Godot 4.7.2. Run from the project
root with GODOT set to the engine path. Keep the window unobscured.

```bash
out=/tmp/bmw-stage-d-light
export HOME="$(mktemp -d)"
export CFFIXED_USER_HOME="$HOME"
"$GODOT" --headless -s tests/test_vault_light.gd
for mode in realism legacy-presentation; do
  export HOME="$(mktemp -d)"
  export CFFIXED_USER_HOME="$HOME" VAULT_OUT="$out/$mode"
  mkdir -p "$VAULT_OUT"
  python3 -c 'import subprocess,sys; subprocess.run(sys.argv[1:],timeout=100,check=True)' \
    "$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
    --fixed-fps 60 --quit-after 1600 -s tests/test_vault_light.gd -- "--$mode" \
    >"$VAULT_OUT/run.log" 2>&1 || exit 1
  grep 'Vault light PASS' "$VAULT_OUT/run.log" || exit 1
done
cmp "$out/realism/geometry.txt" "$out/legacy-presentation/geometry.txt"
```

Each mode writes 64 game frames. Compare aisle, warm, door and cool at
40, 50, 67 and 100 percent. In each filename b means bodycam and f means
flashlight, with 1 on and 0 off. Inspect the receiver edge against polymer,
the glove weave, the sight outline and the unobstructed central pickup.
The test compares shape transforms and local bounds via the two manifests,
checks MP5 lighting and verifies restoration when the AR assets are missing.
Sector 7 keeps its original fill.
Use the integrated moving route to judge enemy tracking and frame time.
