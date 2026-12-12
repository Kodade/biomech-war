# BioMech War

Status: **v0.2.0** — Zero-Config Internet Multiplayer (Auto-UPnP NAT + Live Public Server Browser), Bot Difficulty Presets, Full Gamepad/Controller Support, Co-op Wave Survival (10 Waves + Bosses), Team Deathmatch, Free-For-All, 4 Arena Maps, 10 Weapon/Tactical Classes, Saved Operator Profile & Settings, In-App Update Alert, and Automated macOS (Notarized) + Windows (Azure Artifact Signed) Desktop Exports (Godot 4.3–4.7+, GDScript).

## Key documents

- [README.md](README.md) — installing Godot 4, running the game, controls, and folder layout.
- [docs/DESIGN.md](docs/DESIGN.md) — locked game design spec (weapons, armor, Sector 7 Ruins, characters, multiplayer architecture).
- [docs/ROADMAP.md](docs/ROADMAP.md) — milestone-by-milestone AI-assisted coding playbook for building the game with a beginner.

## Rules for AI assistants

- Target **Godot 4.3+** with **GDScript** (Forward+ or Compatibility renderer).
- Keep all `.tscn` scene files and `.gd` scripts clean, modular, and heavily commented where beginners will read them.
- Preserve fair PvP invariants: Man/Woman and Human/Biomech character choices are **cosmetic only** (identical hitbox, movement speed, and HP).
- Keep multiplayer networking authority-friendly (use Godot's `MultiplayerAPI` / `ENetMultiplayerPeer` patterns so local play upgrades cleanly to Host-and-Join).

## macOS Release Signing & Notarization

- Every `v*` GitHub Release automatically builds, signs, Apple-notarizes, staples, and uploads `BioMechWar-<tag>-macOS-signed.dmg` in [.github/workflows/release-desktop.yml](.github/workflows/release-desktop.yml) whenever the `Kodade` org secrets (`APPLE_CERT_P12`, `APPLE_CERT_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_NOTARY_PASSWORD`) are configured.
- Manual MacBook fallback (defaults to `Developer ID Application: Keith Bloemendaal (7J7BA9AK78)` and `NOTARY_PROFILE=kodade-notarize`; requires an unlocked local keychain):
  ```bash
  ~/projects/biomech-war/scripts/sign_macos_dmg.sh <tag>
  ```
