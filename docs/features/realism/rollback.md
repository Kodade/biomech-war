# Stage I · Presentation rollback and evidence

If a core gate fails, hold rollout. Quit and relaunch with
`-- --legacy-presentation` after the Godot options. It wins even with
`--realism`. Remove both flags and relaunch to recover. Keep the same profile,
bindings and graphics. Never delete saves or rename shipped assets.
See the [activation contract](light.md#activation-contract).

## Player check

1. Use the [platform launch commands](../../DESKTOP_APPS.md#restore-the-previous-look).
   Start normally first. In a solo Bio-Vault match, equip the AR-15, fire,
   reload and aim at a lit doorway. Record any lost sight of the target,
   hand clipping or discomfort. Note your FOV and reticle settings.
2. Quit completely, start in legacy mode and repeat from the same spot.
   Look for the older gloves and rifle. Confirm your settings still match.
3. Quit and start normally. Check that the new arms return and the same
   settings and bindings still work. Stop if either view causes discomfort.

## Automated check

After the normal Godot 4.7.2 import, run from the repository root.

```sh
GODOT=/path/to/godot python3 tests/run_realism_rollback.py
GODOT=/path/to/godot python3 tests/run_realism_rollback.py --capture
```

[The regression runner](../../../tests/run_all.sh) runs the headless phases
after import. It also runs the offline [desktop](desktop.md) and
[performance](perf-qa.md) checks. Captures and exports are separate.

The runner owns a temporary home across processes. It seeds a profile, then
loads and saves it in default, legacy, legacy plus realism, invalid rifle,
missing sleeves and clean default launches. Each save must match the seed
byte for byte. Faults replace only the loaded factory inputs in memory.
The [runtime tests](../../../tests/test_rifle_runtime.gd) separately cover
invalid scenes at load, both flag orders and sight alignment.

Each headless phase exercises both bodies on both factions. Check the logs
for AR-15 reload at 12/30, death cancellation at 12/30, then a visible rifle
receiver after respawn. Moving the player through the crate twice must yield
one 12/90 update while the crate cools down. It must remain unavailable just
before 20 simulated seconds and return just after. Re-entry must give exactly
one 12/150 update. The HUD and inventory must agree.
The runner rejects logged engine errors, timeouts and missing completion
markers. It prints the retained evidence directory and removes the profile.
Optional windowed passes add 1280×720 hip and ADS stills for Resistance Man
with the live HUD at 40% scale. They use a neutral scene.

## Release sheet · pending until recorded on the integrated build

Record build SHA, platform, device, map, spawn, FOV, aspect, sensitivity,
settings, flag order and evidence paths. Repeat on the release commit.
Attach the [route](route.md), [performance](perf-qa.md), [desktop export](desktop.md)
and [network matrix](../../../tests/run_network_matrix.py) results separately.
Check G remote silhouettes and H arena visibility under both modes.
On H builds, require separate headless and rendered spread results for
default, legacy and invalid-rifle launches with both dry and wet controls.
The wet run exercises impact pool creation and reuse. Run the case tests
in both presentations. Use `RENDERED_TESTS=1` on a machine with a display
for the rendered portion of the regression runner.

- [ ] Use a physical mouse and keyboard, then a physical controller. Verify
  remaps, toggle aim, zero shake, bold colored reticle, large HUD, dark flash
  and lower graphics through rollback and recovery. Check 65°, 78° and 105°
  hip FOV through the settings menu at 16:9, 16:10 and ultrawide. Exercise
  60° and 110° only as in-memory test overrides. Profile loading clamps
  saved values to the menu range of 65–105°. For hold ADS,
  release to return to saved FOV. For toggle ADS, release must keep the sight
  raised and a second press must restore the saved FOV.
- [ ] Across all four cosmetics compare controlled hits, early/middle/late
  reload cancels, wall shots, pickup timing, death, respawn and rematch.
  Record ammo and host results. Check locked grips within 5 mm and inspect
  hand silhouettes in motion.
- [ ] Generate the [clean route movies](route.md) with
  `bash tools/rifle_walk.sh "$out/clean" --clean` after setting `out` as in
  the route guide. Privately assign `realism.mp4` and `baseline.mp4` to A
  and B. Hide player filenames and keep the mapping off the rating sheet.
- [ ] Blind five fresh viewers to mode. Alternate A/B order and keep the
  same 15 s Bio-Vault route, spawn, light and settings. Show full speed
  without overlays first. Ask each to describe the reload unaided and
  choose preferred weight before showing the HUD or slow motion. Require
  **at least four of five** to describe the reload unaided and prefer the new weight.
  Stop for discomfort. Investigate and repeat for any nausea, distracting
  sway, missed target or lost tracking.
- [ ] Join from another household. Finish two consecutive matches with
  the same group, including rematch. Compare host and guest hits, pickups,
  score, equipment readability and return to lobby. Then relaunch a guest
  in legacy, rejoin, restore default and rejoin again. Verify settings and
  recovery without duplicate actors or stale scores. Record both match IDs,
  roles, build, interruptions, recovery time and logs without private addresses.

| Viewer | Order | Reload description | Weight choice | Discomfort / sway | Missed target or tracking loss, time | Retest |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | AB | | | | | |
| 2 | BA | | | | | |
| 3 | AB | | | | | |
| 4 | BA | | | | | |
| 5 | AB | | | | | |

| Match | Host / guest | Result and discrepancies | Recovery | Evidence |
| --- | --- | --- | --- | --- |
| 1 | | | | |
| 2 | | | | |
