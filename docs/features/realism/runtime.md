# Stage C local AR runtime

See [Stage C](stage-c.md) for the integrated moving route and evidence.
The local AR-15 uses the imported pair by default for both factions.
See the [launch flags](light.md#activation-contract) for rollback and study mode. Both body choices share the same grip targets.
[Stage E](infiltrator.md) adds the armored rig and [1911 and M24 grips](grips.md).
[Stage F](carbines.md) adds the MP5 and trial R-6. See also the [M870](pump.md), [RPG-7 and Phase-40](power.md) and [throwables and trial equipment](throwables.md). Invalid assets use the existing model path.

## Local activation in v0.9.0

Both body choices and both factions use the same handling. The [launch flags](light.md#activation-contract) apply to the whole inventory.

| Local selection | Presentation |
| --- | --- |
| AR-15 | Imported rifle and faction arms |
| 1911, M24, MP5, M870, RPG-7, Phase-40 | Local weapon parts on the same arm rig |
| R-6 | Imported trial receiver and faction arms |
| Frag, flashbang, smoke, Arc Clamp, Echo | Held equipment or a brief quick-throw overlay |
| Missing or invalid shared assets, legacy mode | Original procedural models |
| Rifle study alone | Stage A AR pose and ordinary models for other slots |

[Stage G world props](world.md) and host inventories never instantiate the local rig. The MP5 keeps the Vault lighting on during the [moving route](route.md). The route tracks its grip separately and checks the original AR wrist positions after the swap back.

## AR motion and sights

WeaponManager owns ammo, the 1.90 s countdown and shot origins. Its child
ViewmodelRoot compensates for the manager transform and presents the
imported pair in camera space. The pair owns only reload motion. The
runtime samples Player.realism_carry once per presentation frame and uses
the motion script's CONTACTS for AudioManager.play_rifle_contact. Crossing
the final cue and finishing on the same frame is valid. Cancelling samples
zero immediately. The generic reload clip is suppressed for this pair.

The lens shader uses the projected center ray and opaque hood depth.
The four HUD bars hide only when the center ray clears the front and rear
hood openings. The center and diagonal muzzle rays share a physics query
with three parallel rays, 35 mm left, right and below the extended bore.
They catch thin jambs and low cover even when the sight line is clear.
Using the full offset keeps the probe stable during pullback.
[Stage D](route.md) caps inward travel against the latest probe while
retaining the eased return and stock near-plane guard.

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

In separate fresh copies, omit either GLB and its import sidecar before import.
Append `-- --expect-fallback` to the first command. Require the missing scene,
ordinary pose and single set of gloves checks to pass in both copies.
The unified runner checks an invalid scene, default and explicit activation,
study mode and rollback, including conflicting flags.

On M2 Max Metal Forward+ with Godot 4.7.2 the normal pink dot centroid
was centered at both native sizes. Bold, recoil and simulated wall views
stayed within 0.11 output pixels. The off-axis raise had no pink center
pixels. Headless checks also cover the 0.4 m physical wall, near/mid/far
rays, turn lag at zero and full shake, all reticle colors and both weights,
hit feedback, interrupted swaps, death and quick frag. See the [route matrix](route.md)
for aspect ratios. Physical input remains a manual check.

## Drop-in weapon models

On every equip, a valid [weapon override](../../../assets/models/weapons/README.md)
takes priority over the local kit in both presentation modes. An override uses
its own Muzzle or the existing firearm offset. Legacy sleeves fill in unless
the model includes Gloves. Quick throws of custom equipment keep the active
model on screen and use the original instant throw.

The local and remote factories check the detached scene before attaching it.
A 3D root needs mesh geometry with finite bounds and no collision bodies,
areas or shapes. Rejected or missing models leave the normal kit selection
intact, including procedural fallback. Only local overrides force layer 2.

Run both checks in a clean imported copy. Fixtures live in memory only.

```sh
"$GODOT" --headless -s tests/test_weapon_overrides.gd
"$GODOT" --headless -s tests/test_weapon_overrides.gd -- --legacy-presentation
```
