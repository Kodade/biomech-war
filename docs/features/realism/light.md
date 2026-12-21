# Stage D · Bio-Vault light

Launch with `-- --realism`. The rack dressing is map-local. Only the local
imported Resistance AR-15 trades the two general blue keys and flashlight
spill for the existing rack spots and cool Vault fixtures. The same camera
fill drops from 2.8 to 0.68. Switching away restores the original masks and
fill. Other arenas keep their usual lighting. The pair stays shadowless.

The six patch panels, screws and dust use three MultiMeshes. One opaque
mesh adds four small wet patches along the drains, leaving two metres clear
between them. The original spill remains. There are no extra lights, probes,
shadow maps, screen passes, collision shapes or per-frame room queries.

## Activation contract

The room and rifle factory both use `vault_light.gd` and its `enabled()`
gate. Keep DEFAULT_ON false through technical QA.
`--legacy-presentation` must win even when both switches are present.
Before changing the default, verify all four flag combinations on the
integrated route and check performance on the target machines. Flip just
the shared default and update the default-off test at release activation.
Missing assets and unsupported characters must retain the ordinary weapon.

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
checks restoration on a slot swap and loads Sector 7 to check fallback.
Use the integrated moving route to judge enemy tracking and frame time.
