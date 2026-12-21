# Stage F · Held equipment

Issue #57. The editable original models are in
[throw_kit.gd](../../../scripts/realism/throw_kit.gd). The held parts use
layer 2 with no physics. They share the validated imported arm pair,
a recessed 34 mm grip and the existing local contact audio pool. No new
external art or audio. Both factions use the same targets.

| Slot | Inventory path | Local silhouette | Pull | Pitch |
| --- | --- | --- | --- | --- |
| 5 | Frag | Olive ribs, yellow collar | Ring | 0.91 |
| 5 | Support with Arc enabled | Three cyan coils | Tab | 0.66 |
| 6 | Flashbang | Two rows of vents | Ring | 1.17 |
| 6 | Echo trial | Wide amber disc | Tab | 1.42 |
| 10 | Smoke | Orange band, extended base | Ring | 0.78 |

## Timing and ownership

[WeaponManager](../../../scripts/weapon_manager.gd) retains input, reload
cancellation, recoil, slot, ammo and the entire 900 ms cooldown. The
authoritative projectile launches immediately. The ready pose places the
support hand on the pull before input. On accepted input the shell and pull
disappear together and the empty glove follows through.
[Throwables](../../../scripts/realism/throwables.gd) samples the cooldown
for contact sounds at 36, 135 and 270 ms. Each plays once even if a frame
crosses multiple cues.

The selected slot keeps its pair. At 657 ms it starts drawing the next
item if available. Empty hands leave the frame until resupply. A quick
throw from another slot temporarily hides the underlying model, returning
it at 315 ms. A full-screen scope retains its view and suppresses this
overlay. Switching, starting another reload, clearing scope or dying
discards the overlay. The manager keeps its original cooldown throughout.
Legacy mode and failed validation use the procedural inventory. [World props](world.md)
follow the replicated slot. In modern mode the airborne prop uses the same
shell design on layer 1 with a warning glow. Collision, damage, fuse and
host proxy paths are unchanged.

## Field Trials audit

- WeaponManager.setup substitutes Echo for flash, Arc for frag and the
  [R-6](carbines.md) for the primary. Its slot table has no other held tools.
- [Last Signal](../../../scripts/last_signal.gd) creates the core with
  _station. The carry step selects slot 3 and locks and empties every
  other slot. The core reappears at the drop point. Neither it nor the
  relay mounts on the player. The [1911](grips.md) remains the held model.
- [Signal Theft](../../../scripts/signal_theft/display.gd) attaches lamps
  and beacons to world stations. The controller scores occupants by site
  distance. [Route rules](../../../scripts/route_rules.gd) select gates.
  Switchyard changes the arena and pickups. The Splicer belongs to the
  enemy. None supplies another local equipment slot or arm attachment.

## Reproduction

Use Godot 4.7.2 in an imported checkout with isolated HOME and
CFFIXED_USER_HOME. Bound each invocation to 100 seconds. Run from the
project root. The captures require a display.

```sh
for mode in --realism --legacy-presentation --missing-arms; do
  "$GODOT" --headless --quit-after 600 -s tests/test_throwables.gd -- "$mode"
done
for size in 1280x720 1920x1080; do
  OUT=$(mktemp -d) "$GODOT" --windowed --resolution "$size" --fixed-fps 60 \
    --audio-driver Dummy --quit-after 200 -s tests/test_throwables.gd -- --realism --capture
  OUT=$(mktemp -d) "$GODOT" --windowed --resolution "$size" --fixed-fps 60 \
    --audio-driver Dummy --quit-after 750 -s tests/test_throwables.gd -- --realism --clearance
  skin=""
  if [ "$size" = 1920x1080 ]; then skin=--infiltrator; fi
  OUT=$(mktemp -d) "$GODOT" --windowed --resolution "$size" --fixed-fps 60 \
    --audio-driver Dummy --quit-after 300 -s tests/test_throwables.gd -- --sector $skin
done
```

On Studio both rigs passed all five items. The test samples 55 poses per
item at 60 Hz including both endpoints. While visible, each part is checked
against skinned Glove vertices using boxes, circular drum envelopes and
torus distances in model metres. Maximum locked gaps were 0.702 mm at
the grip, 1.746 mm at the ring and 2.312 mm at the tab, rounded up.
Minimum sampled clearance was 0.690 mm rounded down. This does not prove
triangle clearance between vertices or frames.

Checks include the 0.4 m cover envelope, zero shake, crosshair, M24 scope,
projectile script, launch, velocity, fuse, equipped and quick use, actual
reload interruption, cooldown, repeat, swap, resupply, death and respawn.
Seed 579 gave identical recoil and next RNG value across all three modes.
Neutral camera runs captured both rigs at each size. Live Sector 7 runs
used frag and a quick flash during AR reload, then returned with 28 rounds.
Both live runs logged the known seven texture RID warning on shutdown.
Network, Air and subjective audio checks remain with integration.

## QA follow-up

The support hand moves down and left so the cuff clears the aim point.
The Echo neck spans 58–72 mm along the handle, overlapping the collar
and disc by 1 mm each. The headless test checks continuity through the
stack and includes the neck in the moving glove checks.

The clearance run hides the HUD and compares the center 48 × 48 pixels
at 720p or 72 × 72 pixels at 1080p with the neutral background for the
first 30 frames at 60 Hz. It exercises both equipped and quick throws on
both rigs. All 20 paths obstructed the target before the correction at
720p. No blocked frames remained at either resolution after the fix.

The integrated seed 59 check after quick frag matched all three original
160 m endpoints in default, legacy and invalid-rifle modes. That result predates [Stage H](impacts.md#seeded-release-regression), which isolates effects from combat randomness.
