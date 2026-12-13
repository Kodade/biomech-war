# Character models (v0.4.0)

BioMech War ships with a **high-craft procedural articulated rig** (`scripts/character_rig.gd`) featuring:

- **Human Resistance:** Tactical helmet with beveled 3-segment amber visor (matching the brand icon), plate-carrier chest rig with pouches & back pack, articulated shoulder pads, hard-shell knee pads, combat boots, and gloved weapon-holding hands.
- **Biomech Infiltrators & Wave Bots:** Dark weathered gunmetal armor plates over exposed titanium endoskeleton, recessed glowing crimson/amber visor slit, chest reactor core vents, exposed dark hydraulic cables, and heavier tiered pauldrons + dorsal back-reactors for **Enforcer** and **Juggernaut** wave bots.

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
