# Character models

The operator preview, remote players and bots all use `scripts/character_rig.gd`. The rig contains no collision objects. The original waist and neck pivots still drive head tracking, including the scaled centre used for crouching.

- **Resistance** operators wear a cloth gaiter, amber wraparound visor, breathing filters, webbing and a radio pack.
- **Biomechs** have a split armored brow, red sensor array, exposed joints, vented spine and front and rear power cells. Look for the raised cooling stacks on Enforcers and the heavier gold shoulder shells on Juggernauts.

## Editing the built-in models

1. Edit the profiles in `scripts/characters/field_suit.gd`. A row describes height, half width, half depth and optional offsets in millimetres, relative to its joint.
2. `section_mesh.gd` groups the geometry by finish and joint. Identical bodies reuse meshes, while each actor owns its damage and light materials.
3. `limb_motion.gd` poses two rigid segments per limb. The stride follows the character’s displacement in local space. Feet use the actor’s floor plane, so they can clip on slopes or steps.
4. Run `godot --headless --path . -s res://tests/test_character_motion.gd` after import. Check both factions in the rotating preview and the moving bots in a match.

## Optional `.glb` Override Path

To swap in custom rigged `.glb` characters (e.g., from Mixamo or Blender):

1. Export a rigged humanoid `.glb` (glTF 2.0) with animation names `Idle`, `Run`, `Death`, and optionally `Stunned`.
2. Drop files into this directory using lowercase underscore names:
   - `man_human_resistance.glb`
   - `woman_human_resistance.glb`
   - `man_biomech_infiltrator.glb`
   - `woman_biomech_infiltrator.glb`
   - Optional Co-op wave bot tier overrides: `biomech_enforcer.glb`, `biomech_juggernaut.glb`
3. Open the project in Godot (or run `--headless --import --quit`) so it imports them. Missing files fall back cleanly to the procedural rig.

## Combat Readability Guarantee

`CharacterRig` ensures `.glb` overrides **never suppress combat readability cues**:

- **Damage & flashbang flashes:** Non-emissive `.glb` surface materials are duplicated per rig and driven by `flash_damage()` / `flash_color()` without mutating shared imported resources.
- **Pre-attack emissive telegraph & overclock:** Emissive `.glb` materials pulse during wind-up, entry telegraphs, and boss overclock; if a `.glb` has no emissive surfaces, an automatic visor-level telegraph beacon activates during wind-up/overclock.
- **Muzzle charge orb:** Lives in `CombatFxOverlay` (always visible even when `ProceduralBody` is hidden) and tracks the rifle muzzle.
- **Directional hit flinch, recovery pose, entry telegraph & death collapse:** Applied via `MixamoPivot` and root rig tweens so every impact and boss telegraph reads identically.

## Fair PvP Invariant

Models are **visual only**. Never add collision shapes to `.glb` overrides or scale player models differently. Every player (`Man`/`Woman`, `Human Resistance`/`Biomech Infiltrator`) shares the exact same `CapsuleShape3D` body (1.80 m) and head `SphereShape3D` hitbox (head centre at `1.62 m`).
