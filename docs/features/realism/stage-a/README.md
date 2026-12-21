# Stage A · AR-15 framing in Bio-Vault

Launch Godot 4.7.2 with `-- --rifle-study` to try the local procedural rifle.
Restart with `-- --legacy-presentation` for the original pose or without
switches for the imported Resistance rifle. Nothing is saved.
The support glove carries the wrist bridge, the sleeves turn toward the elbows
and the magazine follows the hand offscreen briefly before returning from
the left. The same rigid magazine stands in for both magazines. The existing
walking blend drives a small delayed counter-swing. ADS and zero shake
suppress the added carry. The camera, reload timer and hit ray are unchanged.

## Reproduce

Use an imported checkout with a display, Python 3, FFmpeg with libx264 and
ImageMagick 7. From the project root run

```bash
export GODOT=/tmp/bmw-engine/Godot.app/Contents/MacOS/Godot
bash tools/rifle_walk.sh /tmp/bmw-stage-a
bash tools/rifle_walk.sh /tmp/bmw-stage-a/clean --clean
```

Each invocation records study, baseline and default realism with separate
profiles. Each run has a 150-second timeout and a 1,300-frame engine cap.
Play study.mp4 and baseline.mp4 at 1×. Both follow the same 15-second route
with no bots. Walk and strafe past the rack, turn, aim, fire four shots, reload
through the door at 6 seconds, crouch, turn back, fire once and interrupt
the second reload by switching to MP5 and back. Check for 29/116 on return.

The script checks all 900 ticks for matching horizontal position, yaw, FOV,
slot, ammo, reserve and reload time. Each trace.csv records projected centers
before post-processing. Inspect silhouettes.png alongside projections.txt.
The rows show baseline, study and default realism from top to bottom. Columns show
grip, clearance, fetch, insertion and return. Check the full frames around
194, 204 and 213 for sleeve occlusion and the gap below the receiver.

## Studio observations

Godot 4.7.2 on M2 Max, Metal Forward+, 1280×720, 78° hip FOV, native scale,
2× MSAA, bodycam on. Silent 30 fps movies use every other fixed 60 Hz frame.
These captures measure framing only.

| Measurement | Original | Study |
| --- | ---: | ---: |
| Walking palm vertical range, ticks 37–94 | 0.04 px | 4.78 px |
| Palm below frame during 114 reload ticks | 40 | 7 |
| Magazine top below frame | 28 | 6 |
| Palm / magazine top y at 42% | 937 / 871 | 571 / 546 |
| Closest muzzle marker to screen center during reload | 133 px | 114 px |

The support cuff stays attached through the visible pull and return. The
doorway stays visible above the magazine. The stock still fills much of
the lower right and the rigid fingers cannot open independently. The
[imported pair](../stage-b.md) and [moving route](../route.md) cover the
later work on articulation, action timing, sound and lighting. Both Stage A
modes reported seven texture RIDs on exit. See [performance](../performance.md)
for the separate live measurements.

The weapon readability test samples both skins and both body choices,
checking the wrist endpoint, trigger grip, palm contact against magazine
boxes and cancellation. Also run the existing polish test with the study
flag for finish, death and swap cleanup. Use a disposable profile for each.

```bash
for test in test_weapon_readability test_v043_p2_polish test_v022_player_feel test_comfort; do
  profile="$(mktemp -d)"
  HOME="$profile" CFFIXED_USER_HOME="$profile" "$GODOT" --headless -s "tests/$test.gd" -- --rifle-study
done
```
