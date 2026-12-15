# BioMech War

**BioMech War** is a gritty, *Terminator*-inspired biomechanical first-person shooter set in **Sector 7 Ruins (2029 Future-War Night)**. Built in **Godot 4** as a hands-on project to learn game development and AI-assisted coding together.

[Install the latest desktop release](DESKTOP_APPS.md) · [Read the changelog](CHANGELOG.md)

## Features

- Play free-for-all or team deathmatch across four arenas, or team up for ten waves of co-op survival with bosses.
- Host or join a match over LAN, Tailscale or the internet. Share an `S7-XXXX` room code or browse public servers.
- Choose a bot difficulty, save your operator profile and use a controller or keyboard and mouse. Character choices are cosmetic.
- Explore arenas with textured surfaces, spatial audio and optional bodycam effects. Multiplayer hosts validate movement and combat results.

## Run from source

1. Install the [standard Godot 4.7.2 editor](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) to match the tested desktop builds.
2. Run `git clone https://github.com/Kodade/biomech-war.git`.
3. Import `biomech-war/project.godot` in Godot and press **F5**.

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
