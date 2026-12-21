# Stage E · Sidearm and precision rifle

Issue #56. Local slots 3 and 8 use the same validated first-person skeleton
as the AR. [Stage G](world.md) supplies world props. Legacy mode uses the original builders. The local variants add moving parts and omit Gloves. The
optical shader, model changes and joint poses are original project work.

## Integration

WeaponManager tries GripRuntime.equip before the AR path. RifleRuntime.create
applies the rollout, authority, skin and asset checks. GripRuntime keeps the
validated arms, discards the temporary AR instance before entering the tree
and mounts a local weapon. Invalid assets or `--legacy-presentation` leave
the existing model, sleeves and mask in charge. This means a bad AR import
also disables these two grips. Both factions use the same bone names and
poses. See [Infiltrator arms](infiltrator.md) for the shared rig contract.

For Stage F, keep the same equip, ready, present, reload_at and reset
boundary. Use GripMotion.place after the manual AnimationTree sample.
Supply each hand's target in weapon metres, turn about X relative to its
Stage B grip and set the arm bend separately. Put moving meshes below
identity Action and Magazine pivots. Keep Muzzle, Sight, CaseExit, MagWell,
GripLeft and GripRight on the part that owns each point. Each new weapon
needs its own motion and clearance distance. Projectile launchers also
need their original gameplay muzzle, independent of visual carry.

The pistol raises the support wrist and turns the thumb forward below the
slide. The notch, post and case opening travel together through 38 mm.
The last round locks open. The post follows reticle color and weight while
the four HUD bars yield at alignment. The M24 right hand lifts the bolt,
pulls 83 mm and closes it while the left cradles the stock. A reload
accepted during extraction fits the exchange into the remaining time.
Both use existing pooled brass, released at 34 ms and 445 ms respectively.
There are no deferred gameplay events.

The M24 hands the aiming point to the HUD on the first ADS tick. The
local glow switches off immediately. The glass finishes fading at 16% of
the raise and the housing at 32%. Lowering reverses the handoff.
Interruption restores the hip pose even when processing pauses. The original
22° target, sensitivity, crosshair and spread remain in force throughout
the hold. The manager retains the replicated muzzle and camera ray.
No second viewport, collision shape or network field is added.

## Repeatable checks

Use an imported disposable copy and an isolated HOME and CFFIXED_USER_HOME.
Set GODOT to Godot 4.7.2 and OUT to a writable directory. Bound each
invocation to 100 seconds. Repeat captures with `--infiltrator` after
the argument separator in a separate output directory.

```sh
for mode in --realism --legacy-presentation --missing-arms; do
  "$GODOT" --headless --quit-after 150 -s tests/test_realism_grips.gd -- "$mode"
done
for size in 1280x720 1920x1080; do
  "$GODOT" --windowed --resolution "$size" --audio-driver Dummy --fixed-fps 60 \
    --quit-after 150 -s tools/realism/optics/capture.gd -- --realism
done
"$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy --fixed-fps 60 \
  --quit-after 460 -s tools/realism/optics/capture.gd -- --vault
```

The headless test requires both imported rigs and checks both body choices
for each faction. It skins glove vertices against the oriented
grip boxes, tests the moving magazine and bolt, probes three sight
distances and exercises shot, empty lock, early/middle/late cancellation,
quick frag, swap, long-frame cues and return. The neutral run projects
Sight into output pixels. The Vault run drives actual ADS, fire and reload
inputs with normal physics and lighting.

With the Infiltrator integration at 87cdd69, worst sampled glove gap was
1.819 mm, grip compression 0.214 mm, bolt gap 2.252 mm or less and magazine
gap 2.084 mm. Settled sight error stayed below 0.001 output pixel at both
resolutions. The 720p Bio-Vault runs showed the existing seven texture
handles warning on exit. These checks sample contact surfaces and do not
certify every triangle throughout the motion. Physical controller feel,
network acceptance and Air performance remain integration checks.


## Contact and interruption regressions

The firing wrist rotates around the 1911 backstrap while the four finger
roots remain seated. Three thumb joints turn forward above the support
hand. During an exchange the left index stays under the grip as the
floorplate seats. The M24 stock keeps its top edge and provides 15 mm
more clearance underneath for the firing thumb.

The focused test checks the skinned hand triangles in millimetres at
rest and at 35, 50, 68, 70 and 81 percent of reload. It probes support
edges against firing-hand triangles, then checks the actual pistol frame,
grip panels and rifle buttstock against the glove triangles.

The 1911 uses a fitted palm and thumb web generated from cross-sections
in GripFrame coordinates. GripPalm binds those vertices to Wrist_R in
the original glove surface and caches the result per source mesh. The
AR and M24 retain the unmodified import. The test casts from the rear
face of the grip at three lateral offsets and six heights. The center
gap measured 0.50 mm, the upper web 0.60 mm and the largest of all 18
samples 1.21 mm. A separate ray checks support contact within 2 mm.

On the M24 the firing thumb opens and fingers uncurl before the wrist
swings to the bolt. The support hand cradles the floorplate lower to
clear the fore-end. Check both directions of triangle intersection on
the grip, stock and fore-end during release and return, including shot
frames 5, 6, 64 and 65 at 60 Hz and reload phases .29, .30, .70, .796
and .988.

The shot pool can outlive a stopped weapon manager. Interrupting a
pending extraction clears its reference, and the delayed reveal rejects
expired slots. The test interrupts each weapon 16 ms after a shot, runs
the pool alone for three seconds and verifies both cleanup and the next
ejection after cancellation, swap, death and respawn.

## 1911 slide lock and trigger

The local 95 mm barrel keeps its front face at −150 mm and overlaps
the slide by 39.5 mm at full lock. The legacy and world models retain
the 24 mm tip. The local guard allows the firing index to curl onto
the shoe, follow its 2.1 mm travel and straighten during reload. The
shot clock drives the pose only after WeaponManager accepts a round.

The neutral capture ends the pistol sequence with a last-round shot
and a locked-slide frame. The focused test checks barrel overlap, fixed
muzzle face, fingertip distance, trigger travel and triangle clearance
during the press, release and reload transitions. Both rigs measured
0.28–0.30 mm between fingertip and trigger during the firing cycle.
