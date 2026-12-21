# Stage G · Other players

Issue #58. The menu, bots and remote players share CharacterRig. The default follows the existing presentation switch. Start with `-- --legacy-presentation` for the previous suit, generic preview and bot rifle, prop factory and limb motion. The rifle study also retains the previous presentation unless explicitly combined with realism.

## Fitting and ownership

- [WorldProp](../../../scripts/realism/world_prop.gd) is the original editable drawing for the ten replicated slots. SectionMesh bakes millimetre sections into metres with +Y up and −Z forward. Each slot shares one indexed mesh with one surface on world layer 1. The flash material belongs to the actor. There are no downloaded assets, extra textures, colliders, gloves or first-person skeletons in these props.
- Edit the butt, comb and two palm points in `FIT` together with the corresponding geometry. The shoulder and cheek are virtual references for stockless items. The 1911 extends on the centreline with both hands around the grip. Marker3D nodes expose the same fit to inspection. The muzzle marker is cosmetic. The bot firing origin, camera traces and projectile spawns stay with gameplay.
- [FieldSuit](../../../scripts/characters/field_suit.gd) adds webbing, cloth folds, hanging tabs and sole wear to the Resistance kit. Biomech pistons travel ahead of the overlapping cuffs. Both frames use the same shoulder spacing. The belt and upper legs turn separately from the chest. The torso and head used by the hit regions keep their existing transform path.
- [WorldMotion](../../../scripts/realism/world_motion.gd) samples two short vertical rays in physics ticks, excludes the actor and accepts walkable static hits. The existing limb solver aligns the sole, eases the hips down, releases contact during swing and tucks the legs after loss of support. Secondary detail fades from 8 to 18 m. The rig keeps a planted sole aligned with the slope as it turns. From 18 through 24 m the feet share one static ground sample for up to six physics ticks or 30 cm of travel. Beyond 24 m, movement supplies an approximate incline along the direction of travel. The crouched stride shortens behind the hip to clear the knee guard. These adjustments affect the drawn model only.
- Accepted tracer events lift the weapon and drive recoil. Only the raised pose applies pitch from movement snapshots. Damage events add a short weapon dip. These offsets never write to tracked head or torso channels. There is no replicated ADS bit or new RPC. Silent aiming and shots without a tracer cannot be inferred reliably. R-6, Echo and Arc remain offline inventory variants in this base.
- The preview uses the selected primary. Standard, Enforcer and Juggernaut machines retain their tier dimensions, charge, entry, flinch, stun, overclock and collapse paths. Optional character GLBs retain the existing overlay and animation fallback. No character GLB shipped in this checkout.

## Focused checks

Use Godot 4.7.2 on an imported checkout. Each invocation should print zero failures and exit cleanly. The world test uses an ephemeral loopback port for host and observer Player nodes. The legacy and rifle-study invocations stop before opening a connection. All modes load a cached non-emissive PackedScene to exercise custom character visibility and fallback warnings without requiring an external GLB.

```sh
(
  export HOME="$(mktemp -d)"
  export CFFIXED_USER_HOME="$HOME"
  "$GODOT" --headless --import || exit 1
  for test in realism_world character_motion bot_targeting; do
    "$GODOT" --headless --fixed-fps 60 --quit-after 2400 -s "tests/test_$test.gd" || exit 1
  done
  "$GODOT" --headless --fixed-fps 60 --quit-after 300 -s tests/test_realism_world.gd -- --legacy-presentation
  "$GODOT" --headless --fixed-fps 60 --quit-after 300 -s tests/test_realism_world.gd -- --rifle-study
)
```

On Studio the four cosmetics matched for reach, head tracking, capsule, HP and speed. Across ten slots the maximum palm pivot error was below 0.001 mm. This measures anchors, not finger surface separation. The ramp check measures both sole centres within 5 mm on a 0.28 rad cross slope. A second test transforms both boot meshes into ramp space through 1.92 m/s strides on ±0.25 rad slopes at 2, 13 and 20 m. It checks for penetration over 2 mm and verifies swing lift. The turn test measures both boots and shin meshes during a crouching stop and a 180° turn. It requires repeated plants and less than 5 mm of gap during the turn. The suite also checks toe release, jump, landing, near and far detail, preview swaps, boss cues and observer recoil. The existing character motion, 47 hit-region and 41 targeting checks passed.

## Visual review

The bounded capture driver and evidence are in `/tmp/bmw-g` on Studio. The test camera looks down the Bio-Vault west corridor toward (−21, 0, −8). Compare all four shells at 2, 8 and 20 m with 61° vertical FOV, turning each through front, side and rear. Inspect the original PNGs for scale. The sheets crop around the subject.

| Evidence | Coverage |
| --- | --- |
| operators.png, distance.png | 36 views, ordered by Man then Woman, Resistance then Infiltrator |
| props.png, menu.png | Ten close fits and four primary selections in the deployment viewport |
| motion.mp4 | 30 fps. First nine seconds show a loopback observer receiving movement, backward strafe, crouch, jump, landing, tracer bursts, pistol switch, damage and death. Standard, Enforcer and Juggernaut follow with timed cues. |
| ramp.mp4 | Six seconds of forward and backward walking on a temporary 0.25 rad slope in the corridor |

The camera driver supplies trajectories and events to actual Player replicas and bot rigs. It does not exercise a human owner or live matchmaking. Run the release network, hardware and frame-time gates separately.

## v0.8.0 integration rehearsal

On the v0.7.0 full kit, the snapshot slot order is AR-15, MP5, 1911, RPG-7, frag, flashbang, M870, M24, Phase-40 and smoke. Local arm imports and custom first-person weapon scenes stay separate from these world meshes. Legacy and rifle-study modes keep static weapon overrides after removing direct Gloves. A skeleton, skinned mesh, animation mixer, nested Gloves or collision invalidates the detached model. The arm-free world prop replaces the entire rejected model.

The Studio rehearsal used bounded 1280×720 Metal captures. The evidence directory is `/tmp/bmw-gprep.0xefaw`. The files are local QA artifacts and are excluded from the game.

- `distance.jpg` compares four cosmetics at 2, 8 and 20 m from three directions.
- `proof.jpg` shows all ten grips, ramp strides, the three bot warnings and the preview. The individual PNGs include all four preview primaries, stun and collapse.
- `replica.jpg` shows ten snapshots applied directly to an offline Player replica. The separate default world test checks host-to-observer pistol and tracer delivery over ephemeral loopback and rejects local skeletons and gloves.
- The combat authority and hit-region rehearsals substituted a socket-free MultiplayerPeerExtension for the listening peer. The ordinary network suite is still required after integration. A fixture verifies the custom scene path, but no third-party character animation was evaluated.
