# Character models (Milestone 3)

BioMech War ships with a **procedural articulated rig** (`scripts/character_rig.gd`),
so the game runs with no downloaded art. To swap in real Mixamo characters later:

1. Download a rigged male and female humanoid from [Mixamo](https://www.mixamo.com)
   with **Idle**, **Run**, and **Death** clips (optional: **Stunned**).
2. Convert/export to `.glb` (Blender: *File → Export → glTF 2.0*) and keep the
   animation names exactly `Idle`, `Run`, `Death`, `Stunned`.
3. Drop the files here, named `<gender>_<skin>.glb` in lowercase with underscores:
   - `man_human_resistance.glb`
   - `woman_human_resistance.glb`
   - `man_biomech_infiltrator.glb`
   - `woman_biomech_infiltrator.glb`
4. Open the project in Godot so it imports them. `CharacterRig.setup()` checks
   `ResourceLoader.exists(...)` for the matching file, shows the `.glb` instead of
   the procedural body, and plays its clips. Missing files fall back cleanly.

**Fair PvP rule:** models are visual only. Never add collision to them or scale
them differently. Every player and bot keeps the same `CapsuleShape3D` body and
head `SphereShape3D` hitbox no matter which model is shown. Keep the model's head
around 1.62 m so it lines up with the head hitbox.
