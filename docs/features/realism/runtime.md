# Stage C local AR runtime

Integrate motion `71994fc`, stride and audio `e5efa92`, then this change.
Run with `-- --realism` for the local Human Resistance AR-15. Omitting the
flag retains the existing models. The separate `--rifle-study` option still
selects the procedural study. Both Resistance body choices use the same
pair. An invalid pair, Infiltrator or R-6 follows the existing model path.

WeaponManager owns ammo, the 1.90 s countdown and shot origins. Its child
ViewmodelRoot compensates for the manager transform and presents the
imported pair in camera space. The pair owns only reload motion. The
runtime samples Player.realism_carry once per presentation frame and uses
the motion script's CONTACTS for AudioManager.play_rifle_contact. Crossing
the final cue and finishing on the same frame is valid. Cancelling samples
zero immediately. The generic reload clip is suppressed for this pair.

The lens shader uses the projected center ray and opaque hood depth.
Only the four HUD bars hide during aim. Wall clearance uses two world
rays and eased scaling around the eye with a stock near-plane guard.
This is cosmetic. A sudden obstruction can overtake the easing, and the
two rays cannot cover every edge or part of the arm silhouette.

## Focused checks

Use a disposable imported copy, isolated HOME and CFFIXED_USER_HOME,
and a writable OUT directory. Run each command with a 65 second timeout.

```sh
"$GODOT" --headless --quit-after 90 -s tests/test_rifle_runtime.gd
"$GODOT" --headless --quit-after 90 -s tests/test_rifle_runtime.gd -- --realism
for size in 1280x720 1920x1080; do
  "$GODOT" --windowed --resolution "$size" --quit-after 100 -s tools/realism/runtime_capture.gd -- --realism
done
```

In a copy missing the arms GLB and import sidecar, append
`--expect-fallback` after `--realism` to verify procedural fallback.
Register the flagged test in integration so it exercises the new path.

On M2 Max Metal Forward+ with Godot 4.7.2 the normal pink dot centroid
was centered at both native sizes. Bold, recoil and simulated wall views
stayed within 0.11 output pixels. The off-axis raise had no pink center
pixels. Headless checks also cover the 0.4 m physical wall, near/mid/far
rays, turn lag at zero and full shake, all reticle colors and both weights,
hit feedback, interrupted swaps, death and quick frag. Physical input,
full-route playback, different display ratios and network regression
remain integration checks.
