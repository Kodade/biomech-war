# BioMech War

**BioMech War** is a gritty, *Terminator*-inspired biomechanical first-person shooter set in **Sector 7 Ruins (2029 Future-War Night)**. Built in **Godot 4** as a hands-on project to learn game development and AI-assisted coding together.

[Download v0.4.2 from GitHub Releases](https://github.com/Kodade/biomech-war/releases) · [Read the changelog](CHANGELOG.md)

## Features in v0.4.2

- Play free-for-all or team deathmatch across four arenas, or team up for ten waves of co-op survival with bosses.
- Host or join a match over LAN, Tailscale or the internet. Share an `S7-XXXX` room code or browse public servers.
- Choose a bot difficulty, save your operator profile and use a controller or keyboard and mouse. Character choices are cosmetic.
- Explore arenas with textured surfaces, spatial audio and optional bodycam effects. Multiplayer hosts validate movement and combat results.

## Quick Start (macOS / Linux / Windows)

1. **Install Godot 4.7.2 (tested, 4.3+ compatible):**
   - **macOS:** `brew install --cask godot` (or [godotengine.org/download/macos](https://godotengine.org/download/macos))
   - **Arch / Omarchy Linux:** `sudo pacman -S godot`
   - **Windows:** `winget install GodotEngine.GodotEngine`
2. **Clone the repository:**
   ```bash
   git clone https://github.com/Kodade/biomech-war.git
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
