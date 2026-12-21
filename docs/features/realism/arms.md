# Resistance first-person arms

Stage B, issue #53. The standalone asset is local presentation only. Nothing in this branch selects a new model for players or remote peers.

## Mount and pose contract

Instance `assets/realism/arms/resistance.glb` at identity beside the rifle under the local carry transform. Use metres, +Y up, −Z forward. Set every mesh to layer 2, disable shadow casting into the world and omit the procedural Gloves and sleeves when selecting this pair. Keep the same transform and grip markers across cosmetics. No colliders, hit queries, ammo events or network state belong here.

| Reference | Weapon-space position | X rotation |
| --- | --- | --- |
| GripRight | (0, −.082, .102) | −22° |
| GripLeft | (0, .006, −.213) | −90° |
| MagWell | (0, −.035, −.035) | 0° |

Find the single Skeleton3D and AnimationPlayer by type. Each side uses `Upper_L → Forearm_L → Twist_L → Wrist_L` or the corresponding `_R` names. Each wrist parents Thumb, Index, Middle, Ring and Little chains numbered 1 through 3, e.g. `Thumb1_L` is opposition and `Index3_R` drives the fingertip. Apply local rotations relative to rest. The bone Y axis runs along the segment. The cuff follows twist and wrist together. The two upper roots allow independent arm placement.

Sample each action at its imported length (⅓ second at 30 fps) for these targets. Every clip starts at grip. Retain constant tracks so seeking Grip restores both hands.

| Action | End pose |
| --- | --- |
| Grip | Planted firing hand and wrapped support hand |
| StraightTrigger | Extend right index only |
| Release | Straight trigger and open support fingers with opposed thumb moving clear |
| Open | Both hands open for retargeting |
| Magazine | Straight trigger and closed left hand around the seated curved magazine |
| Twist | 24° forearm rotation on each side for skin inspection away from a weapon |

Grip wrist origins are approximately (−.059, −.019, −.150) on the left and (.043, −.069, .157) on the right. Magazine places the left wrist at (−.0476, −.1790, −.0970). Cache the wrist relative to the seated magazine before following its transform. For Stage C use the Magazine endpoint as a constraint target. The direct interpolation from grip lacks a clearance arc. Release first, move the open hand outside the rifle, then blend closed at contact. Drive the chain from the moving magazine only during ownership and reverse the handoff on seating. Preserve the existing 1.90 s clock. The legacy +0.45 rad roll pushes magazine contact below the bottom edge at 78° FOV. Raise the presentation during choreography and review both contacts with the final rifle.

## Source and rebuild

All geometry, motion and texture generation are original to this project and may be edited and distributed with BioMech War. No third-party model, photograph, font, reference frame or texture is embedded. Blender 4.5.5 LTS supplies Python, mathutils and NumPy. The script generates an editable packed blend, the three texture sources and a Y-up GLB. It authors dimensions in millimetres and applies the coordinate conversion before skinning.

Run from the repository root with BLENDER and GODOT pointing at the private executables and an isolated home and cache.

```sh
export OUT="$(mktemp -d)"
SIZE=1024 "$BLENDER" -b --factory-startup --offline-mode --python-exit-code 1 -P tools/realism/arms/build.py
cp "$OUT/resistance.glb" assets/realism/arms/
"$GODOT" --headless --import
"$GODOT" --headless --script res://tests/test_resistance_rig.gd
"$GODOT" --windowed --resolution 1280x720 --quit-after 180 --script res://tools/realism/arms/capture.gd
```

Keep the GLB import preset beside the file. It embeds maps, preserves constant tracks and disables automatic LOD generation for the stitched surfaces. Rebuild with SIZE=2048 in a separate output directory for comparison. Blender can vary tangent rounding on repeat exports. Its packed-channel sampler warning is benign because all channels use identical sampling.

The projected UV islands share a repeating 185 mm tile. Twill supplies colour modulation, Grain stores tangent-space normals baked from the height field and Weave packs micro-occlusion, roughness and metallic in RGB. This is weave-scale occlusion only. Direction changes at projection boundaries can show in macro views. The seven skinned surfaces total 105,026 triangles including the stitched seams. Profile with the final rifle on the Air.

## Validation

The neutral capture uses the procedural AR-15 without Gloves, default hip position, 78° vertical FOV and the existing 0.45 rad roll and lift at native 1280×720. The final three views use an inspection camera. The 1K and 2K full-frame normalized RMS differences were 0.00172 at rest and 0.00122 rolled. No useful extra detail was visible at game distance. The 1K asset is about 10 MiB versus 23 MiB at 2K.

The headless check skins the glove vertices using imported binds and poses. It checks grip, fore-end, lower rail, receivers, guard and eight magazine segments, with up to 1.2 mm soft contact at the pistol grip. It samples the release midpoint and pose endpoints and checks elbow clearance at both camera placements. See the [motion sweep](motion.md) for the integrated reload trajectory.

## Wide-FOV sleeve framing

The cut ring above either elbow can enter the picture at 105°, especially
with the RPG-7, M870, M24 and Phase-40. After the weapon pose and wall
pullback are final, pass the combined camera-relative transform to
`RiflePair.fit_sleeves`. It extends only the upper roots beyond the bottom
plane of a 110° vertical view, allowing 65 mm for the fabric and seams.
Restoring each forearm transform keeps the cuffs, wrists and fingers on
their authored targets. The same plane works across aspect ratios and
does not depend on zoom. Keep the earlier support-arm turn during reloads
so the forearm still clears the magazine.

Run `"$GODOT" --headless --script res://tests/test_sleeve_framing.gd` after
import. The test checks both factions at 60°, 78°, 105° and 110° through
hip and reload poses, including the pump and power slots.
It also forces an extension and checks every descendant for movement.
For visual review, use the local Bio-Vault camera at 16:9, 16:10 and 21:9.
Inspect both edges at hip, 18%, 55% and 82% of reload and the sight picture
on aim. Phase-40 has no magazine reload. Use 110° as a test override only.
