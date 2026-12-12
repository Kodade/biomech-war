# Weapon 3D Model Overrides (`.glb`)

`scripts/weapon_models.gd` automatically checks this folder before building a procedural 3D weapon viewmodel. Drop any `.glb` file using the exact filenames below and BioMech War will load it with **zero code changes**:

| Slot | Weapon | Override Filename |
| :---: | :--- | :--- |
| `1` | AR-15 | `ar15.glb` |
| `2` | MP5 | `mp5.glb` |
| `3` | 1911 .45 | `pistol_1911.glb` |
| `4` | RPG-7 | `rpg7.glb` |
| `5` | Frag Grenade | `frag.glb` |
| `6` | Flashbang | `flashbang.glb` |

## Authoring Tips (Godot 4.3+)

- **Orientation:** Point the barrel forward along **-Z**, top rail / sights along **+Y**, centered on **X = 0**.
- **Muzzle Marker:** Add a child `Marker3D` (or empty node imported as `Node3D`/`Marker3D`) named `Muzzle` at the barrel tip so muzzle flash lighting and bullet tracers originate accurately. If omitted, a default muzzle offset is attached automatically.
- **ADS Alignment:** Fine-tune per-weapon `hip_pos` and `ads_pos` in `scripts/weapon_manager.gd` if your custom mesh has a different sight height.
