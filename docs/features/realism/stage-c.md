# Stage C · Moving Resistance AR-15 in Bio-Vault

Both Human Resistance body choices use the imported arms, magazine motion,
footfalls and reflex sight on the local AR-15 by default.
Restart with `-- --legacy-presentation` to restore the ordinary presentation.
`--rifle-study` still selects the procedural [Stage A study](stage-a/README.md).
The game still owns the camera, hit ray, ammo, reload clock and remote models.

## Reproduce

Use an imported disposable checkout and disposable HOME and CFFIXED_USER_HOME.
On Studio with Godot 4.7.2, Python 3, FFmpeg and ImageMagick 7, run one
capture at a time. Keep the window visible. An obscured window can skip
draws while physics advances, which invalidates the trace.

```bash
export GODOT=/tmp/bmw-engine/Godot.app/Contents/MacOS/Godot
bash tools/rifle_walk.sh /tmp/bmw-stage-c
bash tools/rifle_walk.sh /tmp/bmw-stage-c/clean --clean
"$GODOT" --headless -s tests/test_rifle_motion.gd -- --dense
bash tests/run_all.sh
```

Each pass makes baseline, study and realism movies. The last uses the
game's stereo mix from Movie Maker, trimmed to the first route frame.
Every launch has a 150-second timeout and a 1,300-frame cap. Review
`realism.mp4`, `silhouettes.png` and `projections.txt` in both output
directories. The sheet rows are baseline, study and imported, top to bottom.
The imported trace uses the support wrist and magazine bounds center in
the existing palm and magazine columns. The procedural markers differ,
so inspect the actual glove silhouette too.

## Studio results

M2 Max, Metal Forward+, native 1280×720, 2× MSAA, full motion, no bots.
Each 15-second movie samples every other fixed 60 Hz frame. Both comparison
modes matched baseline on all 900 samples for X/Z, yaw, FOV, slot, ammo,
reserve and reload countdown. Four aimed shots, a moving reload, a hip
shot and an interrupted reload returned to the rifle at 29/116.

- Walking wrist travel was 5.30 px. The wrist and magazine center each
  dipped below frame on six of 114 reload ticks. The closest muzzle marker
  stayed 114 px from center. Frames 194, 204 and 213 show contact, clearance
  and return. The fore-end hides some finger closure on regrip.
- Release, extraction, seating and regrip crossed on ticks 389, 398, 434
  and 470. Only release and extraction repeated at 789 and 798 before
  the MP5 swap at 810. Correlating the synthesized clips against both
  movie mixes placed all six onsets within 14 ms of their crossings.
- During raise the bars stayed through frame 14 and the dot took over on
  frame 15. The [optic check](runtime.md) measured under 0.1 px dot
  centroid error at 720p and 1080p through kick and near-wall scaling.
  With aim held at 56° during reload, the 42% wrist moved from y=759
  to y=636 at 720p. The whole assembly moves together to preserve grip.
- The [motion sweep](motion.md) checks all 115 fixed samples. The runtime
  tests cover empty and partial cues, cancellations, quick throw, death,
  both body choices, fallback, hit feedback, reticle settings, shake and
  a 0.4 m wall. Removing the arms GLB and sidecar in a separate copy also
  selected procedural arms. The [stride tests](stride.md) exercise local
  carry and the existing spatial timer with or without the realism flag.
  A separate flagged co-op run passed on host, client and solo. The only
  peer errors were the expected host rejections of spoofed authority RPCs.

## Follow-up in Stage D

The [integrated route](route.md) added an inward travel limit, safe equip
and two lateral probes for thin jambs. It also added [room lighting](light.md).
The seven texture handles reported at
renderer shutdown also appear in a bare ReflectionProbe reproduction.
These captures do not measure live frame rate. Physical controller and
mouse feel, fresh-viewer review, exported builds and cross-household
matches remain separate checks. See the route matrix for aspect ratios.
