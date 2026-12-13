# BioMech War — Milestone Roadmap & AI-Teaching Playbook

This roadmap is designed for **two people learning game dev + AI-assisted coding together**. Each milestone produces something playable in 1–2 sessions, teaches one core software/game-dev concept, and includes example prompts to show your friend how to steer an AI coding assistant effectively.

---

## Golden Rules for Coding with AI (Share with Your Friend)

1. **Always give context first:** Point the AI to `docs/DESIGN.md` and the exact script you're changing.
2. **One small feature per prompt:** Don't ask *"build multiplayer and smart bots and 3D models."* Ask *"add bullet impact sparks when `weapon_manager.gd` hits a wall."*
3. **Playtest immediately after every change:** Run `F5` in Godot, feel it, and describe what felt off in plain English.
4. **Commit working milestones with Git:** Before trying a big change, run `git add . && git commit -m "working X"` so you can always rewind.

---

## Milestone 1: Playable Sector 7 Prototype *(Included in This Starter Repo!)*

**Goal:** Open Godot 4, press `F5`, and immediately run around **Sector 7 Ruins** shooting Biomech bots with all 6 weapon/tactical classes, picking up vests & ammo.

**What's already built for you:**
- Start menu with **Man / Woman**, **Resistance / Biomech** skin, and **AR-15 / MP5** starting loadout.
- **Sector 7 Ruins** atmospheric blockout (night sky, blue moonlight, volumetric fog, sweeping searchlight, ruined overpass, bunker tunnel, RPG/Vest/Ammo pickups).
- First-person controller (`WASD`, Sprint, Crouch, Jump, ADS).
- All 6 weapon slots (`AR-15`, `MP5`, `1911 .45`, `RPG`, `Frag`, `Flashbang`) with procedural 3D viewmodels.
- Target/Patrol Biomech bots with 100 HP + 100 Armor and headshot detection.

**First AI Exercise for Your Friend (Warm-Up):**
> *"Read `scripts/weapon_manager.gd`. Make the AR-15 kick upward slightly more when hip-firing, add a muzzle flash light that turns on for 0.05 seconds when firing, and make the crosshair expand briefly on each shot."*

---

## Milestone 2: Juicy Gunplay, Sound & Visual Feedback

**Goal:** Make shooting feel *visceral* — audio, sparks, recoil, hitmarkers, and a real kill feed.

**Concepts taught:** Audio buses, GPU particles, tween animations, decoupling UI via Godot signals.

**Tasks:**
- [ ] Add free CC0 sound effects (`assets/audio/`): gunshots (AR-15, MP5, 1911, RPG), reload clicks, explosions, flashbang ring, armor-break metallic crunch, footsteps.
- [ ] Add bullet impact sparks (yellow/orange on metal, dust on concrete) and bullet tracer lines.
- [ ] Add weapon recoil kick + reload tilt animation on the 3D viewmodel.
- [ ] Add hitmarker tick sound + red headshot hitmarker + kill feed in HUD.

**Example AI Prompt:**
> *"In `scripts/weapon_manager.gd` and `scripts/hud.gd`, add a `hit_confirmed(is_headshot, is_kill)` signal. When the player lands a shot, flash a crisp X hitmarker in the center of the HUD (white for body, red for headshot) and play a subtle tick sound."*

---

## Milestone 3: Real 3D Models (Mixamo Characters & Weapons)

**Goal:** Replace the starter geometric viewmodels and bot capsules with stylized Man/Woman characters and real weapon meshes.

**Concepts taught:** 3D asset import (`.glb`), skeletons & `AnimationPlayer`, first-person vs third-person meshes.

**Tasks:**
- [ ] Download 1 male & 1 female rigged character from [Mixamo](https://www.mixamo.com) (with Idle, Run, Aim, Death animations) and import into `assets/models/characters/`.
- [ ] Apply two Godot materials: **Human Resistance** (matte tactical) and **Biomech Infiltrator** (chrome accents + glowing crimson eye emission).
- [ ] Import free CC0 `.glb` models for AR-15, MP5, 1911, RPG, Frag, and Flashbang into `assets/models/weapons/`.
- [ ] Wire the Man/Woman + Skin selection from the main menu to the character model.

**Example AI Prompt:**
> *"I imported `assets/models/weapons/ar15.glb`. Update `scripts/weapon_manager.gd` so slot 1 loads that `.glb` scene instead of the procedural mesh, positioned cleanly in the lower-right of the camera with an ADS target position."*

---

## Milestone 4: Smart Biomech AI Bots & Match Loop

**Goal:** Turn the target dummies into dangerous Terminator-style Biomech bots and add a complete match loop (scoreboard, timer, win screen).

**Concepts taught:** `NavigationRegion3D` pathfinding, finite state machines (Patrol → Hunt → Attack → Take Cover), match state management.

**Tasks:**
- [ ] Bake a `NavigationMesh` over Sector 7 Ruins (courtyard, ramps to overpass, bunker tunnels).
- [ ] Upgrade `scripts/biomech_bot.gd` to patrol, chase players on sight, strafe/shoot back with red laser tracers, and react to flashbangs.
- [ ] Add a match manager: 10-minute timer or first to 25 kills, `Tab` scoreboard, respawn timer, and end-of-match summary.

**Example AI Prompt:**
> *"Upgrade `scripts/biomech_bot.gd` into a 3-state machine: PATROL (walk between waypoints), CHASE (move toward player when within 28m with line of sight), and ATTACK (stop at 14m, fire bursts with slight inaccuracy). If hit by a flashbang, stun the bot for 3 seconds."*

---

## Milestone 5: Localhost & LAN Multiplayer (Godot ENet)

**Goal:** Two players fighting each other in Sector 7 Ruins on the same PC (two windows) or over home Wi-Fi.

**Concepts taught:** Client-server authority, RPCs (`@rpc`), `MultiplayerSpawner`, `MultiplayerSynchronizer`.

**Tasks:**
- [ ] Add **Host Match** and **Join Match (IP)** buttons to `scenes/main.tscn`.
- [ ] Create `scripts/network_manager.gd` using `ENetMultiplayerPeer` on port `7777`.
- [ ] Sync player transforms, Man/Woman + Skin choice, shooting visuals, and server-authoritative damage/kills/pickups.
- [ ] Support mixing real players + Biomech AI bots in the same match.

**Example AI Prompt:**
> *"Read `docs/DESIGN.md` section 7. Create `scripts/network_manager.gd` with `host_game(port)` and `join_game(ip, port)` using `ENetMultiplayerPeer`. Spawn a `player.tscn` per connected peer with proper multiplayer authority so only the local peer controls their own camera and input."*

---

## Milestone 6: Internet Room Codes & Desktop Exports *(Shipped in v0.1.2 / v0.1.3!)*

**Goal:** Send your friend the standalone `BioMech War` desktop app, host a match, text them a 6-letter room code, and play over the internet.

**Concepts taught:** HTTP matchmakers, Cloudflare Workers + KV, packaging & code-signing native desktop builds.

**Completed:**
- [x] Deployed zero-dependency `S7-XXXX` Room-Code Server + branded docs & landing page live at `https://biomechwar.kodade.com`.
- [x] Added GitHub Actions automated desktop builds for macOS, Windows, and Linux (`v0.1.3`).
- [x] Signed macOS `.dmg` with Apple Developer ID (`7J7BA9AK78`).

---

## Upcoming Release Plan (v0.1.x → v0.2.0)

### v0.1.4 — 3 New Arena Maps + Map Selector
- [ ] **Foundry 09 (Cybernetics Assembly Plant):** Multi-level catwalks, glowing crimson assembly vats, steam vents, central RPG pedestal.
- [ ] **Sub-Level Bio-Vault (Underground Lab):** Tight server corridors, cryo-tubes, flickering emergency lights — close-quarters shotgun/MP5/flashbang arena.
- [ ] **Deadlock Bridge (Collapsed Highway Span):** Long AR-15/sniper sightlines across burnt-out convoy wreckage with under-bridge flank catwalks.
- [ ] **Map Selector** in Start Menu & Multiplayer Lobby (Host selects map, synced to all peers).

### v0.1.5 — Expanded Arsenal
- [ ] **M870 Tactical Shotgun** (pump-action multi-pellet spread for tight corridors).
- [ ] **M24 Precision Sniper Rifle** (high-zoom scope overlay, 1-shot headshot).
- [ ] **Phase-40 Plasma Rifle** (contested biomechanical energy weapon pickup with heat gauge instead of mags).
- [ ] **Smoke Grenade** (tactical vision blocker for crossing open sightlines).

### v0.1.6 — UI/UX & Brand Integration Polish
- [ ] Wire official **Brand Kit** into the Godot app: native app icons (`icon.icns`, `icon.ico`, `icon.svg`), self-hosted **Chakra Petch / Inter / JetBrains Mono** fonts in menus & HUD, and `logo-stacked-dark.svg` on the Start Menu.
- [ ] **Settings Menu** (mouse sensitivity, master/SFX volume, FOV slider, fullscreen toggle — saved to `user://settings.cfg`).
- [ ] **Directional Damage Indicator** (crimson arc showing incoming fire direction), **Reload Progress Ring**, and **Tactical Motion Radar**.

### v0.1.7 — Team Deathmatch (Faction Warfare)
- [ ] **Team Deathmatch Mode:** **Human Resistance** (Moonlight Blue `#8CB8FF`) vs. **Biomech Infiltrators** (Optic Red `#FF2A1F`) with team-colored scoreboards, kill feed, and team score win target.
- [ ] Friendly-fire toggle and balanced team assignment for players & bots.

### v0.1.8 — Co-op Wave Survival
- [ ] **Escalating Machine Waves:** 2–8 players team up against progressively harder waves of T-800s and heavy Armored Hunter-Killers.
- [ ] Between-wave resupply drops and wave counter / survival leaderboard.

### v0.1.9 — Bot Difficulty & Controller Support
- [ ] **Bot Difficulty Selector:** `Recruit`, `Veteran`, and `Terminator` presets tuning bot reaction time, accuracy, and aggression.
- [ ] **Gamepad / Controller Support:** Full dual-stick aiming, triggers for ADS/fire, bumpers for weapon switching/throws, and deadzone tuning (Xbox & PlayStation controllers).

### v0.2.0 — Zero-Config Internet Multiplayer (No Port Forwarding)
- [x] Automatic UPnP NAT port mapping, Public Server Browser (`GET /rooms`), and dedicated server CLI (`--dedicated-server --public`).
- [x] Automated macOS Developer ID + notarization + `.app` stapling and Windows Authenticode signing.

### v0.2.1 – v0.3.1 — Multiplayer Reliability, Combat Feel & Tactical Bodycam Overhaul *(Shipped)*
- [x] **v0.2.1:** Co-op wave bot replication & squad lives, host-authoritative combat/scoring/IDs, public-address & room host-token auth, dedicated 8p lifecycle, headshot hit-regions & pickup layers, 720p menu + 10 arena spawns.
- [x] **v0.2.2:** Crouch hitbox/stance sync, controller bindings & analog feel, smart respawn scoring, replicated smoke + 3D spatial combat audio, enemy telegraphs + FFA/perception AI + wave pacing, player-relative team markers.
- [x] **v0.2.3:** Pooled FX/lights, shotgun pellet batching, `ArenaSession` refactor, 15 Hz bounded radar, automated headless Godot regression suite + GitHub Actions CI, atomic Draft → Sign → Publish release workflow.
- [x] **v0.3.0:** Tactical bodycam 3D visual overhaul (`pbr_materials.gd`, `bodycam_post.gdshader`, shadow-casting weapon flashlight, upgraded AR-15/hands, arena dressing, scorch decals) + redesigned `biomechwar.kodade.com`.
- [x] **v0.3.1:** Complete amber-visor desktop/web/docs icon rollout (`icon.icns`, `icon.ico`, OG card) + all 19/19 `v0.2.3` audit fixes (spawn protection, host validation, spatial bot audio, cover-aware explosions/flashbangs, smoke-hidden markers, TDM scoreboard scroll, FFA ties, test profile isolation).

---

## Upcoming Release Plan (v0.4.0 → v0.5.0)

### v0.4.0 — AAA CC0 3D Asset & Studio Foley Audio Overhaul *(Next)*
- [ ] **Real CC0 `.glb` 3D Assets:** Replace box/cylinder primitives with open-licensed (CC0) high-detail tactical weapons (AR-15, MP5, 1911, M870, M24, RPG, Phase-40), articulated gloved hands, biomech/resistance character models, and ruined industrial arena props (barricades, shipping containers, burned-out vehicles, rubble, pipes, streetlamps).
- [ ] **High-Res CC0 PBR Material Library:** Real tiled albedo/normal/roughness/AO maps (concrete, wet asphalt, rusted steel, industrial brick, gunmetal) replacing procedural noise where appropriate.
- [ ] **Studio-Grade CC0 Foley & Weapon Audio:** Replace synthesized procedural clips with punchy CC0 `.ogg` weapon reports, mechanical reloads, brass shell clinks, metallic biomech footsteps, explosions, outdoor/indoor reverb buses, and a 2029 ambient battleground soundbed.
- [ ] **Next-Gen Bodycam Polish:** Dynamic auto-exposure adaptation (dark interior → bright exterior), ejecting brass casings, lingering muzzle smoke, volumetric flashlight dust cone, and optional bodycam audio EQ filter.

### v0.5.0 — Esports-Grade Server Authority & Competitive Netcode *(Planned)*
- [ ] **True Server-Authoritative Movement & Client-Side Prediction:** Move authoritative character physics ticks to the host/dedicated server with client input buffering, local prediction, and smooth server-reconciliation rollback (eliminating client-trusted transforms).
- [ ] **Lag-Compensated Hitscan & Projectile Rewind:** Maintain per-tick server hitbox history snapshots (~250ms ring buffer) so the host re-simulates and validates every shot against lag-compensated target poses (zero client-trusted damage claims).
- [ ] **Competitive Dedicated Server Hardening:** Tick-rate tuning, packet-loss telemetry HUD, spectator/replay hooks, and WebRTC / relay transport exploration for strict symmetric-NAT networks.
- [ ] **Mobile / Touch-Controls Exploration:** iOS (TestFlight) and Android (`.apk`) builds.
