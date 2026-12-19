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

In the development build, select **Practice / Sector 7** offline. Follow the distance and UP/DOWN markers to the west vest, tunnel ammo and overpass power crate. Jump at the ramp edges. One Recruit joins when you take the crate. Fire the RPG-7 from a safe distance, then switch to the Phase-40, fire a short burst and release to cool. Respawning keeps your progress. At the finish, retry or take the same route under fire in a solo **Skirmish** lasting four minutes or until someone reaches ten kills. Both preserve career totals and your last normal deployment. See the [roadmap](ROADMAP.md) for playtest goals.

### Deployment options · development build

- **Practice → Options** hides the timer and target or starts an unguided run from the opposite courtyard. Find the power crate without markers, radar blips or combat. Options shows your latest local time even when the timer is hidden.
- **Customize → Saved Kits** previews Breach, Overwatch and Warm-up. Apply one or rename and overwrite a slot with the current setup, including preset and bot count. Field Trials stay separate. Starting Primary picks the gun in hand. You still carry all four primaries and the 1911. Lobby clients apply only the opening gun. Hosts keep the lobby’s team assignments when applying team rules.
- **Settings → Controls** lets you change keyboard, mouse and controller bindings, confirm swaps, tune aim and scope speeds, toggle aim or crouch and limit controller cycling to firearms. Esc or Start cancels input capture. Use arrows or the D-pad to move, Enter or A to select and Esc or B to go back.
- **Settings → Audio & Comfort** lets you sample ambience, feedback and UI sounds separately. Preview reticle color and weight, enlarge HUD prompts or choose a dark flashbang effect with the same duration and obscuration.
- **Graphics → Bodycam, shadows & performance** adjusts grain, color fringing, vignette and Foundry bath shadows. The experimental offline test compares floor and bridge views with shadows on and off. Choose **Apply recommendation** to accept a change. Results describe those views only.

## Round presets and Field Trials · development build

Open **Customize** or the host’s **Map & Match Settings**. Select the preset beside Mode and the bot count beside Bot Difficulty. Use left and right on the keyboard or D-pad to reach both selectors.

| Preset | Free-for-All | Team Deathmatch | Co-op |
| --- | --- | --- | --- |
| Classic (default) | 25 kills or 10 minutes | 35 kills or 10 minutes | 10 waves |
| Short | 10 kills or 4 minutes | 15 kills or 4 minutes | 3 waves through the first Enforcer |

Choose 0–5 bots in competitive modes. Solo FFA with zero bots is an unscored warm-up. Solo team play needs one opposing bot. Short results have their own records. Warm-ups, Short and Field Trials leave Classic career totals, best wave and Continue unchanged.

Choose **Field Trials** on the main menu. Use arrows or D-pad to move, Enter or A to select, and Esc or B to go back.

- **Switchyard 12** offers a duel against one bot or 2v2 with three bots offline. You can also [host a private match](PLAYING_MULTIPLAYER.md#switchyard-12) with exactly two or four people. Choose a starting end and use your selected round preset. Private rematches swap ends. Listen for the sorter in the mail car and the electrical hum in the trench. Classic pickups put both power weapons at Dispatch. Split Power moves the RPG-7 to the mail car and the Phase-40 to the service trench.
- **Co-op Support** starts ten solo waves on your chosen arena. Shoot either end of the Splicer’s green repair cable on wave four. The Arc clamp replaces frag and interrupts attacks or repairs. Choose either trial or both.
- **Echo Puck** replaces flash in a Sector 7 skirmish. Throw it with Quick Flash (Q or D-pad left by default). Nearby bots investigate three seconds of footsteps and a reload. Shoot the blinking puck or wait for its final click.
- **R-6 Carbine** replaces the AR-15. Tap once per shot, up to four shots per second. You have 12 rounds and deal 42 damage per body hit. Both kit trials end after four minutes or 10 kills.
- **Weekly Route** starts the clock when you move. Cross the amber gates in order and jump at the ramp edges to finish on the overpass. Standard has five gates. Expert adds a sixth and narrows each gate. Copy a code or paste one such as `S7-V1-X-000123`. New routes appear Mondays at 00:00 UTC. Finish to earn the local Night Runner plate, see your path and splits, and replay against your best for that exact code.
- **Last Signal** is a two-room solo mission in Bio-Vault. Use the displayed interaction prompt (E or Y when free, or **Start → Use Station** on a fully bound pad). Copy the iris, then choose Repairs for the west route without a Splicer or Press for the shortcut without an Enforcer. Carry the core with the 1911. Follow the return markers to recover a dropped core. Dock it and defeat both enemies. Stay within the relay ring or return within ten seconds.
- **Signal Theft** selects Deadlock Bridge. Choose a team and Deploy, or start from a [private lobby](PLAYING_MULTIPLAYER.md#signal-theft). Hold the moving site uncontested to score. Tap T or R3 to mark, or hold and release to send an order. Rebind Team Ping in Controls → Equipment.

A listen host can also [save a three-match rotation](PLAYING_MULTIPLAYER.md#arena-rotation) and let the group vote between rounds.

## Controls

Default bindings in the development build follow. Pause for your current bindings.

| Action | Key / Mouse |
| :--- | :--- |
| Move | `W` `A` `S` `D` |
| Sprint / Crouch / Jump | `Shift` · `C` or `Ctrl` · `Space` |
| Aim Down Sights (ADS) | `Right Click` |
| Fire / Throw | `Left Click` |
| Reload | `R` |
| Switch Weapons | `1` AR-15 · `2` MP5 · `3` 1911 .45 · `4` RPG-7 · `5` Frag · `6` Flashbang · `7` M870 · `8` M24 · `9` Phase-40 · `0` Smoke |
| Cycle / Last firearm | Mouse wheel or LB/RB · `V` or Y |
| Quick Throw | `G` (Frag) · `Q` (Flashbang) · `F` (Smoke) · D-pad right / left / down |
| Live Scoreboard | Hold `Tab` |
| Pause Menu / Release Mouse | `Esc` |

## Previewing These Docs Locally

```bash
uvx --with mkdocs-material mkdocs serve
```
Then open `http://127.0.0.1:8000` in your browser.
