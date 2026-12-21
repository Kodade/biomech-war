![BioMech War — Sector 7 · 2029](assets/brand/social/og-image-1200x630.png)

# BioMech War

**[Website & Downloads](https://biomechwar.kodade.com/) · [Documentation](https://biomechwar.kodade.com/docs/) · [Releases](https://github.com/Kodade/biomech-war/releases)**

A gritty, Terminator-inspired biomechanical first-person shooter built in **Godot 4** as a hands-on project to learn game development and AI-assisted coding.

## Play the desktop game

[Download the latest release](https://github.com/Kodade/biomech-war/releases/latest) and follow the [install guide](https://biomechwar.kodade.com/docs/guide/install/). Choose the signed DMG on macOS, the ZIP on Windows or the tar.gz on Linux. Players do not need Godot.

[Desktop v0.9.2](CHANGELOG.md) speeds up first weapon swaps, keeps a single aiming point as the M24 scope comes up and removes a sharp edge in close smoke. The [install guide](https://biomechwar.kodade.com/docs/guide/install/#restore-the-previous-look) explains how to restore the previous look. Use the same version on every machine. See the [multiplayer guide](docs/PLAYING_MULTIPLAYER.md) for setup and test coverage, and [Your first match](docs/guide/first-match.md) for a walkthrough from Practice to online play.

## Run from source

### 1. Install Godot 4.7.2

Use the [standard Godot 4.7.2 editor](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) to match CI and desktop exports. Package managers may supply a different version.

For local checks, export `GODOT` as the absolute editor path and set `export GODOT_BIN="$GODOT"` for desktop builds. New builds start in realism mode. Launch with `-- --legacy-presentation` to restore the previous look for one session. See [rollback checks](docs/features/realism/rollback.md), [performance probes](docs/features/realism/perf-qa.md) and [desktop smoke tests](docs/features/realism/desktop.md).

### 2. Open and Play
1. Launch **Godot 4**.
2. Click **Import** and select `project.godot` in this folder.
3. Press **F5** to open the start menu. Pick an arena thumbnail or use the **Arena** dropdown, then click **Deploy** for solo play. **Quick Play** always starts in Sector 7 Ruins. For a game with friends, see the [multiplayer guide](docs/PLAYING_MULTIPLAYER.md).

**First run.** Choose **Practice / Sector 7** while offline. Follow the distance and UP/DOWN markers to the west vest, tunnel ammo and overpass power crate. Jump at the ramp edges. One Recruit joins when you take the crate. Fire the RPG-7 from a safe distance, then switch to the Phase-40, fire a short burst and release to cool. Respawning keeps your progress. Retry or choose **Skirmish** at the finish for a solo fight lasting four minutes or until someone reaches ten kills. Both leave your career and **Continue Last Deploy** unchanged. Use **Esc → Main Menu** to leave early.

### Deployment options

- **Practice → Options** hides the timer and target or starts an unguided run from the opposite courtyard. Find the power crate without markers, radar blips or combat. Options shows your latest local time even when the timer is hidden.
- **Customize → Saved Kits** previews Breach, Overwatch and Warm-up. Apply one or rename and overwrite a slot with the current setup, including preset and bot count. Field Trials stay separate. Starting Primary picks the gun in hand. You still carry all four primaries and the 1911. Lobby clients apply only the opening gun. Hosts keep the lobby’s team assignments when applying team rules.
- **Settings → Controls** lets you change keyboard, mouse and controller bindings, confirm swaps, tune aim and scope speeds, toggle aim or crouch and limit controller cycling to firearms. Esc or Start cancels input capture. Use arrows or the D-pad to move, Enter or A to select and Esc or B to go back.
- **Settings → Audio & Comfort** lets you sample ambience, feedback and UI sounds separately. Preview reticle color and weight, enlarge HUD prompts or choose a dark flashbang effect with the same duration and obscuration.
- **Graphics → Bodycam, shadows & performance** adjusts grain, color fringing, vignette and Foundry bath shadows. The experimental offline test compares floor and bridge views with shadows on and off. Choose **Apply recommendation** to accept a change. Results describe those views only.

### Graphics and frame rate

Open **Settings → Graphics**, or press **Esc** in a match to see the current controls and preview changes against the live scene. The preset changes only 3D resolution and edge smoothing. The HUD stays at window resolution. Lighting, shadows, materials and the bodycam filter are independent of the preset.

| Preset | 3D scale | MSAA |
| --- | ---: | ---: |
| Quality | 100% | 4× |
| Balanced | 67% | 2× |
| Performance | 50% | 2× |

New profiles on Retina Macs start at 40% with 2× MSAA. Other screens start at Quality. Existing graphics settings are preserved. Use **Camera Shake** to reduce motion or turn it off.

Turn on **Show FPS in match** and move through a busy area to compare. Fine-tune the scale from 40% to 100% in one-point steps or change anti-aliasing separately. At 50%, each dimension is halved, so the 3D view renders one quarter of the pixels. Choices save locally.

### Sound

Try stereo headphones in Bio-Vault. Walk past a server rack, turn around and follow the change in fan noise. On Deadlock Bridge, compare the burning convoy on the roadway with the sound of the river below. The active camera controls the mix, even at reduced render scale.

The game includes the finished audio files. To learn how the nine positional loops and six short cues are made, see [the offline generator](assets/audio/tools/generate_detail.py) and [the arena placements](scripts/arena_soundscape.gd). Dedicated servers skip playback.

## Round presets and Field Trials

Open **Customize** or the host’s **Map & Match Settings**. Select the preset beside Mode and the bot count beside Bot Difficulty. Use left and right on the keyboard or D-pad to reach both selectors.

| Preset | Free-for-All | Team Deathmatch | Co-op |
| --- | --- | --- | --- |
| Classic (default) | 25 kills or 10 minutes | 35 kills or 10 minutes | 10 waves |
| Short | 10 kills or 4 minutes | 15 kills or 4 minutes | 3 waves through the first Enforcer |

Choose 0–5 bots in competitive modes. Solo FFA with zero bots is an unscored warm-up. Solo team play needs one opposing bot. Short results have their own records. Warm-ups, Short and Field Trials leave Classic career totals, best wave and Continue unchanged.

Choose **Field Trials** on the main menu. Use arrows or D-pad to move, Enter or A to select, and Esc or B to go back.

- **Switchyard 12** offers a duel against one bot or 2v2 with three bots offline. You can also [host a private match](docs/PLAYING_MULTIPLAYER.md#switchyard-12) with exactly two or four people. Choose a starting end and use your selected round preset. Private rematches swap ends. Listen for the sorter in the mail car and the electrical hum in the trench. Classic pickups put both power weapons at Dispatch. Split Power moves the RPG-7 to the mail car and the Phase-40 to the service trench.
- **Co-op Support** starts ten solo waves on your chosen arena. Shoot either end of the Splicer’s green repair cable on wave four. The Arc clamp replaces frag and interrupts attacks or repairs. Choose either trial or both.
- **Echo Puck** replaces flash in a Sector 7 skirmish. Throw it with Quick Flash (Q or D-pad left by default). Nearby bots investigate three seconds of footsteps and a reload. Shoot the blinking puck or wait for its final click.
- **R-6 Carbine** replaces the AR-15. Tap once per shot, up to four shots per second. You have 12 rounds and deal 42 damage per body hit. Both kit trials end after four minutes or 10 kills.
- **Weekly Route** starts the clock when you move. Cross the amber gates in order and jump at the ramp edges to finish on the overpass. Standard has five gates. Expert adds a sixth and narrows each gate. Copy a code or paste one such as `S7-V1-X-000123`. New routes appear Mondays at 00:00 UTC. Finish to earn the local Night Runner plate, see your path and splits, and replay against your best for that exact code.
- **Last Signal** is a two-room solo mission in Bio-Vault. Use the displayed interaction prompt (E or Y when free, or **Start → Use Station** on a fully bound pad). Copy the iris, then choose Repairs for the west route without a Splicer or Press for the shortcut without an Enforcer. Carry the core with the 1911. Follow the return markers to recover a dropped core. Dock it and defeat both enemies. Stay within the relay ring or return within ten seconds.
- **Signal Theft** selects Deadlock Bridge. Choose a team and Deploy, or start from a [private lobby](docs/PLAYING_MULTIPLAYER.md#signal-theft). Hold the moving site uncontested to score. Tap T or R3 to mark, or hold and release to send an order. Rebind Team Ping in Controls → Equipment.

A listen host can also [save a three-match rotation](docs/PLAYING_MULTIPLAYER.md#arena-rotation) and let the group vote between rounds.

## Controls

These are the default bindings. Pause to see your current bindings.

| Action | Input |
| :--- | :--- |
| Move | `W` `A` `S` `D` |
| Sprint | `Shift` |
| Crouch | `Ctrl` or `C` |
| Jump | `Space` |
| Aim Down Sights (ADS) | `Right Click` |
| Fire / Throw | `Left Click` |
| Reload | `R` |
| Switch Weapons | `1` AR-15 · `2` MP5 · `3` 1911 .45 · `4` RPG · `5` Frag · `6` Flashbang · `7` M870 · `8` M24 · `9` Phase-40 · `0` Smoke |
| Cycle / Last firearm | Mouse wheel or LB/RB · `V` or Y |
| Quick Throw | `G` (Frag) · `Q` (Flashbang) · `F` (Smoke) · D-pad right / left / down |
| Release Mouse / Pause | `Esc` |

## Project Structure

```text
biomech-war/
├── AGENTS.md              # Short instructions for AI coding assistants
├── docs/
│   ├── DESIGN.md          # Complete Game Design Document
│   └── ROADMAP.md         # Milestone-by-milestone AI-teaching playbook
├── project.godot          # Godot 4 project configuration & input map
├── scenes/
│   ├── main.tscn          # Start menu (Man/Woman + Skin + Loadout) & Arena loader
│   ├── sector7_ruins.tscn # First arena map (2029 Future-War Night)
│   ├── player.tscn        # First-person controller, camera, weapons, HUD
│   └── biomech_bot.tscn   # Patrol / target dummy Biomech enemy
└── scripts/
    ├── main.gd
    ├── player.gd
    ├── weapon_manager.gd
    ├── projectile_rocket.gd
    ├── projectile_grenade.gd
    ├── pickup.gd
    ├── biomech_bot.gd
    └── hud.gd
```

## Where to Go Next

Read [docs/DESIGN.md](docs/DESIGN.md) for the full design spec, then walk through [docs/ROADMAP.md](docs/ROADMAP.md) milestone by milestone with your AI coding assistant.

## License & Copyright

**Copyright © 2026 ContractorKeith and Curtis Beck.**

BioMech War's core game and self-hosted room-code server are licensed under **GNU AGPL-3.0** (see [LICENSE](LICENSE)). Official hosted multiplayer (`https://biomechwar.kodade.com`) and future premium add-ons are governed by our open-core model — see [docs/LICENSING.md](docs/LICENSING.md) for details.
