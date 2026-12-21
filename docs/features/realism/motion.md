# Stage C · Resistance AR reload

After mounting the [Stage B pair](stage-b.md) under the carry node, construct
`RifleMotion.new(pair)` once from `scripts/realism/rifle_motion.gd`. Call
`sample(seconds, empty)` with elapsed reload time and the empty state captured
at reload start. Sample zero immediately on interruption. Both zero and 1.90
restore the same local pose. The parent owns hip placement, aim and recoil.
Freeing the pair also frees its manual AnimationTree.

The blend space uses the imported AnimationPlayer's Grip, StraightTrigger,
Release and Magazine endpoints. Release opens only the support hand. The
wrist follows an outward curve around the receiver and the whole arm follows
the correction before fitting the sleeve once. The right wrist stays planted.
From 0.50 to 1.23 the left wrist and magazine share one translation in rifle
space. One mesh represents both magazines, with the exchange below frame
at 0.89 and an offset return arc. The empty reload cycles the imported
Action part by 42 mm. The support hand stays on the seated magazine during
that stroke. There is no separate hand operation of the charging handle.

Runtime plays each crossed entry in `CONTACTS` once, skipping bolt on partial
reloads. Release is at 0.47 s, out at 0.63, seat at 1.23, bolt at 1.48
and grip at 1.83. The sampler has no sound or gameplay callbacks.

An accepted AR round curls the three index joints while the charging handle
stays still. A burst holds the press. Releasing fire or running empty relaxes
it over 100 ms. Reload, interruption and switching clear the press. The
support fingers open in sequence and compress at contact. To regenerate
the Resistance cloth folds after an arms import, run
`"$GODOT" --headless -s tools/realism/rifle/folds.gd` in the project root.
The original sleeves remain available if the cloth mesh is missing.

## Reproduce

Use an imported isolated checkout and disposable profile as in Stage B.
Set GODOT to Godot 4.7.2 and OUT to the profile's output directory.

```sh
"$GODOT" --headless -s tests/test_rifle_motion.gd -- --dense
python3 -c 'import subprocess,sys; subprocess.run(sys.argv[1:],check=True,timeout=100)' \
  "$GODOT" --windowed --resolution 1280x720 --quit-after 500 -s tools/realism/motion_capture.gd
ffmpeg -framerate 15 -i "$OUT/%03d.png" -c:v libx264 -pix_fmt yuv420p "$OUT/quarter.mp4"
```

The default test samples 17 triangle poses. Dense adds all 115 samples at
60 Hz including both endpoints. The sweep checks all seven skinned surfaces
against the four moving or fixed rifle parts in both edge directions.
It also checks wrist locks, reverse seeks, interruption and exact reset.

Studio review used the detached Player camera at hip, 78° vertical FOV,
50 mm near plane and neutral light. The magazine and glove remain in frame
at 25%, 42% and 57%. The well is exposed during the dip. The fore-end
partially hides finger closure at regrip. First and last frames matched
pixel for pixel. The [runtime tests](runtime.md) and [moving route](route.md)
cover near-wall movement, recoil, audio and gameplay interruptions.
