# BioMech War

**BioMech War** is a gritty, *Terminator*-inspired biomechanical first-person shooter set in **Sector 7 Ruins (2029 Future-War Night)**. Built in **Godot 4** as a hands-on project to learn game development and AI-assisted coding together.

## Features (v0.1.2)

- **Arsenal:** AR-15, MP5, 1911 .45 Pistol, RPG-7, Frag Grenade, Flashbang, Bulletproof Vests (+100 Armor), and Ammo Crates.
- **Playable Characters:** Cosmetic **Man / Woman** selector + **Human Resistance** or **Biomech Infiltrator** skins (equal hitboxes, HP, and movement speed for fair PvP).
- **Smart Biomech AI Bots:** 4-state Terminator AI (`PATROL`, `CHASE`, `ATTACK`, `STUNNED`) with line-of-sight detection, strafing plasma bursts, and flashbang stun reactions.
- **Arena Match Loop:** 10-minute timer, 25-kill target, Hold-`Tab` live scoreboard, 3s respawn countdown, `Esc` pause menu, and Victory/Defeat summary screen.
- **2–8 Player Multiplayer:** Localhost, LAN Wi-Fi, Tailscale, and **`S7-XXXX` Internet Room Codes** + headless `--dedicated-server` CLI mode.

## Quick Start (macOS / Linux / Windows)

1. **Install Godot 4.3+:**
   - **macOS:** `brew install --cask godot` (or [godotengine.org/download/macos](https://godotengine.org/download/macos))
   - **Arch / Omarchy Linux:** `sudo pacman -S godot`
   - **Windows:** `winget install GodotEngine.GodotEngine`
2. **Clone the repository:**
   ```bash
   git clone https://github.com/ContractorKeith/biomech-war.git
   cd biomech-war
   ```
3. **Launch the game:**
   - **macOS:** `/Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/biomech-war`
   - **Linux:** `./play.sh`

## Controls

| Action | Key / Mouse |
| :--- | :--- |
| Move | `W` `A` `S` `D` |
| Sprint / Crouch / Jump | `Shift` · `C` or `Ctrl` · `Space` |
| Aim Down Sights (ADS) | `Right Click` |
| Fire / Throw | `Left Click` |
| Reload | `R` |
| Switch Weapons | `1` AR-15 · `2` MP5 · `3` 1911 .45 · `4` RPG-7 · `5` Frag · `6` Flashbang |
| Quick Throw | `G` (Frag) · `Q` (Flashbang) |
| Live Scoreboard | Hold `Tab` |
| Pause Menu / Release Mouse | `Esc` |

## Previewing These Docs Locally

```bash
uvx --with mkdocs-material mkdocs serve
```
Then open `http://127.0.0.1:8000` in your browser.
