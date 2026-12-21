# Stage B · Resistance and AR-15 together

Issue #53 introduced a detached local asset pair. The [local runtime](runtime.md)
now assembles it on each eligible equip using [round-local scenes](performance.md).
The [arm source](arms.md) and [rifle source](rifle.md) describe the editable
Blender inputs, rights, texture budgets and individual import checks.

## Stage C handoff

Call `preload("res://scripts/realism/rifle_pair.gd").create()` only when the
local presentation selects this combination. Keep the procedural model on
null. On success, parent the returned Node3D under the local camera and set
its carry transform. Omit the old gloves and sleeves. Free the pair together.
Leave remote characters, hit rays, collision, damage and ammo on existing paths.

The rifle and arms remain identity siblings. The factory checks the six marker
frames, four rigid part bounds and pivots, seven skin meshes including
their bind-pose dimensions and vertex skinning channels, 38-bone hierarchy
and six complete animation clips before returning. All eleven draws use layer
2 with shadow casting and GI disabled. Use `rests` by rifle child name and
`bone_rests` by skeleton index. Keep these snapshots unchanged.

Sample a fresh clip on `player` before applying `fit_support_sleeve(lift)`
once per pose. Use the Stage A lift fraction and put the roll on the pair
itself. The helper redirects the left elbow around the planted wrist and
extends the upper sleeve up to 24 cm to keep its cut end outside the view.
The uncorrected roll exposed the end against the background. The firing hand
stays planted. The revised Magazine endpoint clears the lip and floorplate,
and Open moves the right palm 1 mm clear of the grip bevel.

## Neutral review

After importing with Godot 4.7.2, use a display and an isolated profile.
Set GODOT to the executable and run from the repository root.

```sh
export OUT="$(mktemp -d)"
export HOME="$OUT/home" CFFIXED_USER_HOME="$OUT/home"
export XDG_DATA_HOME="$OUT/data" XDG_CONFIG_HOME="$OUT/config" XDG_CACHE_HOME="$OUT/cache"
mkdir -p "$HOME"
python3 -c 'import subprocess,sys; subprocess.run(sys.argv[1:],check=True,timeout=45)' \
  "$GODOT" --windowed --resolution 1280x720 --quit-after 150 -s tools/realism/pair_capture.gd
(cd "$OUT" && magick montage hip.png ads.png roll.png Release.png Magazine.png \
  regrip.png side.png contact.png -tile 2x4 -geometry 480x270+1+1 sheet.jpg)
```

Reviewed on M2 Max, Metal Forward+, native 1280×720. The first six images
use the detached Player camera with neutral ambient and directional light.
Hip uses 78°, ADS uses 56° and the near plane is 50 mm. The stock clears
that plane by 5 mm at ADS and the clear aperture centers on the sight line.
At −0.82 rad roll with the Stage A lift, both sleeves exit below frame.
The left cuff stays connected and the seated magazine remains visible.
The hood and fore-end obscure some finger motion from behind. The last
two sheet views inspect grip and magazine contact from the side at 45°.
The separate `partial.png` checks the sleeve edge at 70% lift.
Roll and regrip differed by zero pixels.

The runner includes `test_rifle_asset`, `test_resistance_rig` and
`test_rifle_pair`. A glove-only test missed 519 Ripstop triangle pairs
crossing the magazine at full roll. Redirecting the elbow left cleared
the floorplate while preserving the wrist pose. Both directions of triangle
edge tests now cover all seven surfaces against all four rifle parts at
0, 25, 50, 70, 75 and 100% lift for Grip, Open, StraightTrigger, Release,
Magazine and regrip. No crossings remained. Independent Blender BVH checks
confirmed both endpoints. Minimum glove vertex clearance
was 0.325 mm at the lip and 0.174 mm at the floorplate proxy.

These are static endpoints. See [motion](motion.md) for the clearance arc
and moving magazine, [runtime](runtime.md) for cancellation, swaps and recoil,
and the [route matrix](route.md) for framing across FOVs and aspect ratios.
Twist is a skin inspection pose only.
