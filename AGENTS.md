# BioMech War

Status: **v0.1.5** — 4 Arena Maps, 10 Weapon/Tactical Classes (AR-15, MP5, M870 Shotgun, M24 Sniper, 1911 .45, RPG-7, Phase-40 Plasma, Frag, Flashbang, Smoke), ENet Multiplayer, S7-XXXX Room Codes, and Desktop Exports (Godot 4.3–4.7+, GDScript).

## Key documents

- [README.md](README.md) — installing Godot 4, running the game, controls, and folder layout.
- [docs/DESIGN.md](docs/DESIGN.md) — locked game design spec (weapons, armor, Sector 7 Ruins, characters, multiplayer architecture).
- [docs/ROADMAP.md](docs/ROADMAP.md) — milestone-by-milestone AI-assisted coding playbook for building the game with a beginner.

## Rules for AI assistants

- Target **Godot 4.3+** with **GDScript** (Forward+ or Compatibility renderer).
- Keep all `.tscn` scene files and `.gd` scripts clean, modular, and heavily commented where beginners will read them.
- Preserve fair PvP invariants: Man/Woman and Human/Biomech character choices are **cosmetic only** (identical hitbox, movement speed, and HP).
- Keep multiplayer networking authority-friendly (use Godot's `MultiplayerAPI` / `ENetMultiplayerPeer` patterns so local play upgrades cleanly to Host-and-Join).
