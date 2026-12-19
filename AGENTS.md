# BioMech War

Status: **v0.5.0-rc.1** is the draft household playtest candidate. **v0.4.7** remains the latest public release. See [the changelog](CHANGELOG.md) for release details.

## Key documents

- [README.md](README.md) — installing Godot 4, running the game, controls, and folder layout.
- [docs/DESIGN.md](docs/DESIGN.md) — locked game design spec (weapons, armor, Sector 7 Ruins, characters, multiplayer architecture).
- [docs/ROADMAP.md](docs/ROADMAP.md) — milestone-by-milestone AI-assisted coding playbook for building the game with a beginner.

## Rules for AI assistants

- Target **Godot 4.7.2** with **GDScript** (Forward+ or Compatibility renderer).
- Keep all `.tscn` scene files and `.gd` scripts clean, modular, and heavily commented where beginners will read them.
- Preserve fair PvP invariants: Man/Woman and Human/Biomech character choices are **cosmetic only** (identical hitbox, movement speed, and HP).
- Keep multiplayer networking authority-friendly (use Godot's `MultiplayerAPI` / `ENetMultiplayerPeer` patterns so local play upgrades cleanly to Host-and-Join).

## macOS Release Signing & Notarization

- [Desktop release CI](.github/workflows/release-desktop.yml) requires signed Windows and signed, notarized and stapled macOS builds before publication. The Mac ZIP is a signing input only. Publish only the signed DMG for macOS.
- The Kodade signing secrets are `APPLE_CERT_P12`, `APPLE_CERT_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID` and `APPLE_NOTARY_PASSWORD`.
- For manual recovery, follow [the verified artifact procedure](docs/DESKTOP_APPS.md#manual-macos-recovery). Never use a release ZIP as signing input.
