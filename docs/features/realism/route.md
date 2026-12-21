# Stage D · Bio-Vault route

Use an imported disposable desktop checkout with Godot 4.7.2, FFmpeg,
ImageMagick 7 and Python 3. Keep the game window visible and run one capture
at a time. Occlusion can advance physics without drawing a frame. Every
launch gets its own profile, a 150 s timeout and a 1,300-frame limit.

```bash
export GODOT=/tmp/bmw-engine/Godot.app/Contents/MacOS/Godot
out=/tmp/bmw-stage-d-route
bash tools/rifle_walk.sh "$out"
bash tools/rifle_walk.sh "$out/clean" --clean
bash tools/realism/route_matrix.sh "$out"
```

Watch the HUD movies at 1× in realism, study, baseline order. Reverse that
order for clean playback. Each MP4 uses 450 alternate frames from a 900-tick
run and the same run's trimmed stereo game mix. Clean hides the entire HUD
layer, including the bodycam post effect. The separate matrix isolates that
effect with the HUD still visible. The baseline passes `--legacy-presentation`
explicitly and rejects the imported rifle. The realism movie and matrix use the game default.

| Seconds | Observable checks |
| --- | --- |
| 0–3 | Walk toward the amber rack, strafe right past the near edge, stop in the server lab. |
| 3–6 | Turn to containment, hold aim, fire four shots, lower the rifle. |
| 6–9 | Keep walking through the airlock. A visual-only Infiltrator runs across the far opening during the 114-tick reload. |
| 9–12 | Turn left inside containment, ease up to the west wall, crouch and stand. |
| 12–15 | Turn toward the entrance, fire once, swap to MP5 during extraction and return ready at 29/116. |

The harness instantiates CharacterRig without a player, bot, collider or
network identity. It advances locomotion at 5.1 m/s and checks the moving
foot and crossing position. The game owns movement, weapons and the reload
clock. Compare `projections.txt`, `trace.csv` and `silhouettes.png`. The
procedural palm and imported wrist are different landmarks.

## Camera matrix

The default project letterboxes. The harness matches the root content size
to each test window so the camera actually sees 1280×720, 1152×720 or
1680×720. It simulates all ticks and renders 12 selected views per run.
The matrix checks the pink reflex dot against screen center in the actual
render before JPEG compression, at settled aim and during recoil. It also
compares the 78° 16:9 trace with zero shake and with the filter disabled.
To repeat one interrupted cell, append its FOV and resolution to the matrix
command, for example `110 1152x720`. This rechecks the entire set.

In `matrix/readability.jpg`, rows group 60°, 78° and 110°, each in 16:9,
16:10 and 21:9 order. Columns show aim, release, crossing, seating, standing
at the wall and crouching. Inspect the full-size JPEGs for hand silhouettes.

## Wall regression

The camera and gameplay muzzle stay in place. The local rifle still eases
toward an 80 mm clearance buffer. If the eased scale would use more than
half that buffer, the rig follows the measured wall distance immediately.
The same scale applies to both hands and the weapon about the eye.

The matrix repeats 78° at 1280×720 with full forward input through the
stop. Its X trace deliberately diverges from the 42% stick run. The
checker measures both speeds where the wall is 0.55–1.10 m away and
checks the muzzle gap every tick through crouch. The headless runtime
suite also limits frame-to-frame travel and checks the gameplay source.
Repeat the extra cell with `78 1280x720 --fast`.

The [runtime suite](runtime.md) also strafes across both sides of a
1.4 m opening at 60 Hz. Each jamb is 100 mm thick and 400 mm ahead.
At 3.6 and 6.2 m/s it holds ADS without reloading and repeats at hip.
The 9.2 m/s sprint is hip only. With just the center and diagonal rays,
the hip muzzle passed the right face by 570 mm and the aimed barrel
mesh passed either face by 403 mm while the muzzle marker stayed clear.
With the parallel rays, all ten passes kept at least 76 mm of muzzle
and 79 mm of forward mesh clearance where they overlapped the jamb.
The stock cleared the near plane by at least 4 mm. The suite checks the
camera, gameplay origin, projected sight and dot handoff on every tick.

The standing hip test places a 1.40 m barrier 700 mm ahead, 100 mm deep.
The handguard extended 21 mm below its top with all four earlier rays clear.
The underside ray left 107 mm between the muzzle and the front face after
one 60 Hz update. Raising the sight cleared the barrier and restored the dot
without moving the camera or gameplay origin.

## Studio evidence with Vault lighting

Godot 4.7.2 on M2 Max, Metal Forward+, 100% scale and 2× MSAA.
The nine camera cells and two comfort runs matched on player X/Z, yaw,
stance, aim state, ammo, reserve, reload time, slot and operator position
through all 900 samples. FOV also matched between runs with the same hip
setting. Maximum measured dot error was under 0.3 px. Zero shake removed the
camera offsets and roll, with 0 px walking wrist travel versus 5.30 px at
full shake. Locked wrist drift in rig space stayed below 0.001 mm relative
to the initial grip or first magazine contact. The dense motion test checks
the actual skinned geometry separately.

| Hip FOV | Wrist outside / 114 | Magazine outside / 114 | Closest muzzle to center |
| --- | ---: | ---: | ---: |
| 60° | 6 | 14 | 152 px |
| 78° | 5 | 6 | 115 px |
| 110° | 0 | 0 | 65 px |

The 60° crop cuts off more of the fetch and low carry. The 110° view
makes the hands and crossing operator smaller. Release and seating remain
in frame. The progress bar overlaps the operator and the fore-end briefly
hides the right side of the crossing. Check clean playback as well.

On equip the rifle assumes a wall at 0.4 m until its first physics probe.
This handles slot changes after the current render update without querying
the physics space during input. The headless test covers the instant swap,
two additional renders without physics and extension in open space.

Both HUD and clean passes matched the baseline gameplay trace for all
900 ticks. The slow approach measured 1.92 m/s with at least 75 mm of
muzzle clearance. Full input measured 6.20 m/s with at least 74 mm.
The MP5-to-rifle key swap at a 400 mm wall put the muzzle 277 mm from
the eye on the switch frame and 278 mm before the next physics update.

The six contact sounds in both stereo mixes trailed the corresponding
animation ticks by 5.5, 5.3, 13.3, 10.7, 7.2 and 4.7 ms, measured by
cross-correlation with the original synthesized clips. Release, extraction,
seating and regrip occurred at ticks 389, 398, 434 and 470. Only release
and extraction repeated at 814 and 823 before the swap at 835.

The [lighting checks](light.md) produced 64 frames per mode across four
scales with matching collision manifests. Warm rack highlights and cool
containment reflections remain visible at 40%, though fine details soften.
The original fill and flashlight mask returned on swap. Sector 7 kept the
original fill. Before activation, default and combined rollback runs matched explicit legacy.

## Remaining checks

The fixed jamb test samples forward receiver vertices. Angled obstacles,
arm clearance and rapid turns still need playtesting. The crossing rig has
no AI or network identity.
Seven texture handles still appear at shutdown as in Stage C. Fixed-rate
movies cannot establish live frame time, physical input comfort or fresh
viewer preference. Repeat those checks and target hardware QA on the integrated
candidate before release.
