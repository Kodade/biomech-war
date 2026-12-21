# Stage F · MP5 and R-6

Issue #57, first pair. These presentations run on the local authority only.
The MP5 keeps the 30-round automatic slot, 850 rpm and 56° aim. The solo
R-6 trial keeps the 12-round semi-auto slot, 250 ms interval and 44° aim.
The camera applies recoil before resolving the ray. The flash follows the
visual muzzle while the replicated sound and tracer keep the original MP5
or AR source. No additional camera, collision, network state or input.

## Art and motion

The MP5 extends the project's procedural model locally. The shorter rails,
ribbed pad, well, handle and sliding bolt use the existing materials.
The smaller rear dots frame a front post in the selected reticle color.
The R-6 uses the original Stage B Blender source and finish. Rebuild with
the [rifle procedure](rifle.md), appending `r6` after `1024` and copying
only `r6.glb` beside its import sidecar. No third-party assets are added.

The trial caches the replacement scene with the inventory. The adapter
checks both corners of each named mesh bound within 1 mm before replacing
Receiver. The invalid R-6 test replaces each part with a 1 mm cube in turn. UpperReceiver
and Optic carry copper vertex tint, Buttstock ends at 181 mm, and Bolt
moves inside the ejection window. The 2.1× hood keeps the lens centered.
The default dot is cyan. Custom reticle colors and bold size still apply.
The HUD bars stay until the camera ray clears the aperture.

| Event | MP5 | R-6 |
| --- | ---: | ---: |
| Case leaves port | 23 ms | 45 ms |
| Bolt in battery | 67 ms | 115 ms |
| Magazine release | 400 ms | 475 ms |
| Magazine clear | 576 ms | 684 ms |
| Seat | 1008 ms | 1197 ms |
| Close handle on empty | 1360 ms | 1615 ms |
| Regrip | 1536 ms | 1824 ms |
| Transfer ammo | 1600 ms | 1900 ms |

The manager supplies the countdown. Motion samples the elapsed fraction
and crosses each sound cue once, including on a single completion frame.
The hand follows the curved magazine, then works the handle on empty.
A tactical reload returns directly to the fore-end. Cancel restores the
assembly. A second accepted shot releases any preceding pending case.

## Next adapters

Add a preload and one entry to the adapter list in WeaponManager's
`_refresh_viewmodel`. Implement `equip(id, actor, assets, slot)` and return
null for other IDs. Call RifleRuntime.create with the AR ID for shared
validation. Keep the default procedural builder usable on its own. Mount
the replacement before ready, prime the manual tree once and use
GripMotion.place after sampling. Use local pivots for moving parts and
framing_offset for visual translation. Use the existing reload_at, reset,
equip_pose and present boundary. Keep projectile origins independent of
visual pullback. Check death, rapid reuse and the [remote prop](world.md)
before enabling a new shot effect.

## Verification on Studio

Run in an imported disposable copy with isolated HOME and CFFIXED_USER_HOME,
Godot 4.7.2 and a 100 second subprocess timeout per command. Use a fresh
OUT directory for each run. Repeat both captures with `--infiltrator`.

```sh
for mode in --realism --legacy-presentation --missing-arms --invalid-r6; do
  "$GODOT" --headless --quit-after 400 -s tests/test_carbines.gd -- "$mode"
done
for size in 1280x720 1920x1080; do
  OUT=$(mktemp -d) "$GODOT" --windowed --resolution "$size" --audio-driver Dummy \
    --fixed-fps 60 --quit-after 180 -s tools/realism/optics/capture.gd -- --carbines
done
OUT=$(mktemp -d) "$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
  --fixed-fps 60 --quit-after 460 -s tools/realism/optics/capture.gd -- --carbines --sector
```

Minimum signed glove distances in mm across the sampled locked poses follow.
Both body choices use the same skeleton. Negative values indicate compression.

| Faction | Weapon | Trigger grip | Fore-end | Magazine | Handle |
| --- | --- | ---: | ---: | ---: | ---: |
| Resistance | MP5 | 1.08 | 0.47 | 0.82 | 1.16 |
| Infiltrator | MP5 | 1.08 | 0.47 | 0.82 | 1.16 |
| Resistance | R-6 | −0.14 | 1.32 | 1.13 | 2.34 |
| Infiltrator | R-6 | −0.14 | 1.32 | 1.13 | 2.34 |

The test deforms Glove with the imported weights and checks oriented
proxies for the grips, receiver, guard, magazine arc, floorplate and latch.
It samples nine phases, including the MP5 magazine well lip at .25, .26, .63 and .64. This cannot rule out every triangle intersection
between samples. The 720p and 1080p camera runs showed distinct stock,
post and hood silhouettes, with settled sight errors below 0.001 pixel.
The live 720p Sector 7 runs used actual ADS, fire and reload inputs. Both
reported the existing seven texture RID warning at shutdown.

Seeds 5702 and 5701 hit a 25 mm target at 15 m after camera kick. Compare
the printed seeded lines across modes for endpoint, view kick and next RNG
value. The suite also covers first equip, both bodies, near cover, quick
frag, interrupted reloads, long frames, death, respawn and pooled reuse.
Network acceptance, physical controller feel and Air performance remain
integration checks.


## Integration checks

The MP5 steel lip sits 4 mm higher on the well and the support hand
grasps the magazine 2 mm lower. The closest sampled lip gap is 0.33 mm.
A separate Studio triangle check at 1% intervals through an empty reload
found no glove intersections with the 82 MP5 meshes on either rig.

The inventory updates its cached sleeve scene when the selected faction
changes. It retains the rifle and trial receiver. Swapping clears pending
brass. A late frame or catch-up shot checks the pool's existing lifetime
before revealing a case. The headless test runs these interruptions and
starts each cosmetic comparison with a fresh impact pool. It removes the
physical quick frag after checking the throw so it cannot block the next
seeded shot.
