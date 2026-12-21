# Stage F · Power crate

Issue #57, slots 4 and 9. PowerKit uses the shared local rollout gate,
validated arms, manual finger tree and GripMotion.place. It modifies fresh
instances of the project's procedural weapons. No new asset or physics
body is required. Legacy mode, missing arms and custom weapon GLBs keep
the normal builder. Remote props and the host inventory stay independent.

## What moves

The RPG-7 has an open side sight, shortened shoulder tube, wooden support
pad and a removable round. The support glove follows the collar from
below the camera, aligns the stem, then drives it back 120 mm. Only the
upper sleeve extends to keep its cut end below frame. The 2.4 s countdown
crosses release, pickup, seat, latch and regrip at 9%, 34%, 68%, 73% and
94%. Local pitched rifle contacts follow these crossings. The rocket
disappears on discharge. Cancel reads the actual magazine again, even
after the visible seating stroke. Only completion transfers a round.

The Phase-40 has a lower forward grip, a short stock with seven heat
strips, two heat pipes and ten moving vanes. A private material shifts
from cyan to orange with heat. Cutoff opens the vanes further and plays
a pitched pressure hiss. Unlock gives a short closing click. Re-equipping
samples current heat without replaying the hiss. WeaponManager retains
the 7.5 heat increment, 250 ms delay, 28 units/s cooling and 2.2 s lock.
Both sights use the selected color and weight and keep the HUD bars
until centered. Cover pullback and carry affect only the visual assembly.

## Gameplay boundary

The local Phase-40 still spawns from the original manager-space muzzle
(0, .016, −.58) plus 150 mm along the shot. This can put a bolt beyond a
nearby wall. The host proxy has no visual muzzle and uses the existing
wall-clamped launch, as do rockets. Correcting that discrepancy would
change combat. No launch, RPC, damage or timing changes are included.

## Repeat on Godot 4.7.2

Use a freshly imported checkout, isolated HOME and CFFIXED_USER_HOME,
and a 100 second process timeout per command. Check the zero-failure
summaries and compare both launch logs. No network connection is used.

```sh
for mode in --realism --legacy-presentation --missing-arms; do
  "$GODOT" --headless --quit-after 400 -s tests/test_power_kit.gd -- "$mode"
done
for mode in --realism --legacy-presentation; do
  "$GODOT" --headless --quit-after 400 -s tests/test_power_launch.gd -- "$mode"
done
export OUT=$(mktemp -d)
"$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy --fixed-fps 60 \
  --quit-after 540 -s tools/realism/power_capture.gd -- --realism
"$GODOT" --windowed --resolution 1920x1080 --audio-driver Dummy --fixed-fps 60 \
  --quit-after 540 -s tools/realism/power_capture.gd -- --realism --infiltrator
```

The contact test skins the glove vertices on both rigs at every 60 Hz
sample through reload and a heat/vent sweep. It bounds penetration with
the part boxes and tapered cylinders. Distance to a point on the flat
portion of each beveled pad bounds the actual surface gap from above.
The limit is 5 mm at every lock and 1.2 mm compression throughout.
Studio measured at most 2.64 mm at the trigger and 1.33 mm on the
support pads and collar, with at most 0.14 mm box compression.

Launch tests read the spawned projectile before physics advances. They
compare position, velocity, recoil and the next seeded random draw across
first-frame equip, moving carry, aim, immediate swap and offline host_input
at 4 m and 420 mm. Both launch logs matched. Live Bio-Vault captures
cover hip, ADS, firing, retrieval, seating and overheat. Studio Metal
reported seven texture RIDs at shutdown in both resolutions and in the
existing carbine Bio-Vault capture control.

## Low cover during RPG reload

The barrel rays pass above waist-high cover while the loading hand moves
through it. During RPG reload only, the physics probe also sweeps a
680 mm square below the eye along the view direction. It excludes the
operator and uses the existing world mask. Its starting point stays
relative to the camera so visual pullback cannot feed back into the next
probe. Only the local presentation uses the shorter clearance.

The regression places a 110 mm thick barrier 825 mm ahead with its top
260 mm below eye level. It samples the deformed glove and each visible
rocket part's bounds every frame at 60 Hz through ammo transfer. At
`ceb5147` each faction had 70 frames with glove vertices inside the box
and 21 with overlapping rocket bounds. Both counts dropped to zero in
headless and Metal runs. The rendered command saves eight frames per rig.

```sh
"$GODOT" --headless --fixed-fps 60 --quit-after 500 -s tests/test_power_cover.gd -- --realism
OUT=$(mktemp -d) "$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
  --fixed-fps 60 --quit-after 500 -s tests/test_power_cover.gd -- --realism
```
