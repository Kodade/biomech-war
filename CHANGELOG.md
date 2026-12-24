# Changelog

All notable changes to **BioMech War** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.9.3] - 2026-12-24

- Other players and bots take a lower step at slow walking speeds, such as with a lightly tilted stick. Crouching, walking and sprinting at full speed look the same. Movement speed and hit detection are unchanged.
- The copyright notice in the apps, website and docs names ContractorKeith.

Use v0.9.3 on every machine for multiplayer. To restore the previous look for one session, launch with `-- --legacy-presentation`. Launch normally to switch back.

**Playtesting still open**

The open playtests listed under v0.9.2 still apply.

## [0.9.2] - 2026-12-21

- First weapon swaps are faster in both presentations. Preparing models during deployment can add a short wait before play.
- Thrown grenades leave your hand as soon as they launch. The M24 shows one aiming point as you raise or lower the scope.
- The AR-15 trigger finger follows each burst. Hands and sleeves move more naturally during reloads, and other players’ boots make better contact with slopes.
- Smoke no longer shows a sharp diagonal edge up close. In a ten-minute Foundry 09 test with eight enemies on an M2 MacBook Air, the default presentation improved from 25.5 to 51.3 FPS. Heavy smoke can still bring the frame rate below 60 FPS.

Use v0.9.2 on every machine for multiplayer. To restore the previous look for one session, launch with `-- --legacy-presentation`. Launch normally to switch back.

**Playtesting still open**

The five-viewer reload and weapon-weight check, physical mouse and controller testing, and signed Windows gameplay across households are still pending. The multiplayer test covers Team Deathmatch, a map change for Free-for-All and one more match in the same lobby.

## [0.9.1] - 2026-12-21

Weapons reuse mesh data during assembly to reduce work the first time you equip them. You may still notice a brief hitch on the first swap after launch, especially with the MP5 or M870. Aim, damage and weapon timing are unchanged.

Use v0.9.1 on every machine for multiplayer. To restore the previous look and silent cases for one session, quit and launch with `-- --legacy-presentation`. Launch normally to switch back. Your settings carry over.

**Playtesting still open**

- Show both presentations to five fresh viewers. At least four of five should describe the reload without a progress indicator and prefer the new sense of weight.
- Record any discomfort or trouble tracking targets. Check aim and movement with a physical mouse and controller.
- Play two consecutive matches across households in the same lobby and compare results on every machine.

Automated checks do not establish these playtest results.

## [0.9.0] - 2026-12-21

Look for wet drains in Sector 7, heat ripples in Foundry 09, convoy tracks on Deadlock Bridge and rail hardware in Switchyard 12. Metal throws sparks, stone kicks up dust and spent cases tick when they land. Frag blasts leave a brief scorch mark on nearby floors. Cover, pickups and tactical smoke are unchanged.

The old GPU impact effect accidentally advanced the random sequence used by combat. After an impact, later shots can differ from v0.8.0 even with the same starting seed. With or without effects, gameplay now follows the no-effects sequence. The spread formula, aim, damage and shot timing are unchanged.

Use v0.9.0 on every machine for multiplayer. Launch with `-- --legacy-presentation` to restore the previous look and silent cases for one session. Both modes include the randomness fix.

**Playtesting still open**

- Show both presentations to five fresh viewers. At least four of five should describe the reload without a progress indicator and prefer the new sense of weight.
- Record any discomfort or trouble tracking targets. Check aim and movement with a physical mouse and controller.
- Play two consecutive matches across households in the same lobby and compare results on every machine.

Automated checks do not establish these playtest results.

## [0.8.0] - 2026-12-21

The deployment preview now shows your selected primary. Bots and other players hold each weapon differently, including a two-handed grip on the 1911. Nearby operators plant their boots on ramps. At a distance, foot placement is approximate.

A visible tracer briefly raises the remote weapon and shows recoil. The weapon follows the player’s pitch only while raised. You cannot reliably tell when another player aims down sights or fires without a tracer. Hitboxes, movement, damage and shot timing are unchanged. Use v0.8.0 on every machine for multiplayer. Launch with `-- --legacy-presentation` to restore the previous look for one session.

**Playtesting still open**

- Show both presentations to five fresh viewers. At least four of five should describe the reload without a progress indicator and prefer the new sense of weight.
- Record any discomfort or trouble tracking targets. Check aim and movement with a physical mouse and controller.
- Play two consecutive matches across households in the same lobby and compare results on every machine.

Automated checks do not establish these playtest results.

## [0.7.0] - 2026-12-21

Choose Human Resistance or Biomech Infiltrator to see your gloves and sleeves across all ten slots and Field Trials. Watch the 1911 slide lock open on the last round, work the M24 bolt or load the M870 one shell at a time. The MP5 and R-6 have distinct sights and reloads. The RPG-7 shows the round seating, and the Phase-40 vents as it heats up.

Quick throws briefly bring your equipment into view. The projectile still launches as soon as the throw is accepted. Shot paths, ammo timing, hitboxes and other players’ views stay the same. Launch with `-- --legacy-presentation` to restore the original presentation for one session. Use v0.7.0 on every machine for multiplayer.

**Playtesting still open**

- Show both presentations to five fresh viewers. At least four of five should describe the reload without a progress indicator and prefer the new sense of weight.
- Record any discomfort or trouble tracking targets. Check aim and movement with a physical mouse and controller.
- Play two consecutive matches across households in the same lobby and compare results on every machine.

Automated checks do not establish these playtest results.

## [0.6.0] - 2026-12-21

Choose Human Resistance and equip the AR-15 to see the new first-person rifle, gloves and reflex sight. Both body choices get the same view. Watch the support hand pull the magazine free, seat its replacement and return to the grip. Footsteps and reload sounds follow the movement.

In Bio-Vault, warm rack lights and cool lab fixtures now light the rifle and gloves as you move between rooms. Look for patch panels on the racks and wet patches beside the drains.

These changes are on by default. They leave shot paths, reload timing, hitboxes and other players’ views of your character unchanged. To restore the previous look for one session, launch the game with `-- --legacy-presentation`. Use v0.6.0 on every machine for multiplayer.

**Playtesting still open**

- Ask five new viewers which presentation they prefer and whether they can describe the reload without the progress bar.
- Check aiming and movement with a physical mouse and controller.
- Play two consecutive rematches across households in the same lobby and compare results on every machine.

## [0.5.0] - 2026-12-19

Stay together for a rematch. The host can change maps and modes in the same lobby, save a three-match rotation and let the group vote between rounds. Use v0.5.0 on every machine.

- Join by room code, cancel a pending connection and see when the host confirms your spot. Matches wait for players to load. Players with matching callsigns keep separate scores and career stats.
- Learn the Sector 7 power crate route in Practice, then try a four-minute Skirmish. Neither changes your career totals or last deployment.
- Fixed a co-op error when a bot’s death message arrived after its body disappeared.
- Choose Classic or Short rounds, set up to five competitive bots or try three waves of co-op.
- Play Signal Theft on Deadlock Bridge or try Switchyard 12 duels and 2v2 with Classic or Split Power pickups, solo or in a private lobby.
- Try the Echo Puck, R-6 Carbine and Co-op Support trials offline. Recover the core in Last Signal or share Weekly Route codes and earn the Night Runner plate.
- Save three kits, rebind controls and tune aiming, camera shake, HUD prompts, flash effects, audio and graphics. Crates have distinct shapes and weapons have updated gloves and sights.
- On macOS, install from the signed DMG. New Retina profiles start at 40% render scale with 2× MSAA.

Automated tests cover local multiplayer with simulated lag and packet loss. We haven’t tested consecutive matches across households. [Share feedback](https://github.com/Kodade/biomech-war/issues) if your group tries them.

## [0.5.0-rc.1] - Draft

This playtest build leaves v0.4.7 as the latest public release. Use the same candidate on every machine. Play two matches in a row across households with two friends using identical callsigns. After each match, check that the scores stay separate and everyone returns to the same lobby.

### Solo play and customization

- Try the Echo Puck and R-6 Carbine in separate Sector 7 skirmishes, or recover the signal core in the two-room solo Last Signal pilot.
- Share weekly route codes, compare matching local times and earn the Night Runner plate.
- Save a three-match arena rotation as host and vote between rounds. Compatible older guests can follow the rotation without voting.
- Preview, rename and overwrite three local kits in Customize. See current weapon and grenade bindings before applying a setup.
- Hide the Practice timer or try an unguided Sector 7 run from a new start. Check your latest power crate time in Options.
- Rebind gameplay inputs, tune aim and scope speeds, toggle aim or crouch, and switch to the previous firearm with V or Y.
- Sample three audio channels, preview the reticle, enlarge HUD prompts and choose a dark flashbang effect.
- Tune bodycam effects and Foundry bath shadows. Try an experimental offline graphics test and decide whether to apply its recommendation.
- Distinguish power, armor and ammo crates by shape. Updated gloves and sights reuse weapon geometry across equips.

### New match options

- Choose Classic or Short in solo play and hosted matches. Set up to five competitive bots. Short rounds have separate records, including a three-wave co-op sampler.
- Open Field Trials for solo Switchyard 12 duels and 2v2, Split Power pickups, and ten-wave solo co-op with the Splicer, Arc clamp or both.
- Host a private Switchyard 12 duel or balanced 2v2 with friends. Choose Classic or Split Power. Completed rounds swap starting ends. Cache reminders hide during pause and resume afterward. The mail car and trench sound the same whichever arena you played before.
- Play Signal Theft solo or in a private lobby on Deadlock Bridge. Mark positions, send team orders and compare hold and contest times. Teams swap sides on return to the lobby.
- Keep playing Classic with guests on the previous development build. Hosts see an update warning before starting incompatible rules.

### Getting started and playing together

- Learn the Sector 7 power crate route in offline Practice, then try a four-minute solo Skirmish. Both preserve career totals and Continue.
- Join by code, cancel a pending connection and see the roster once the host confirms your place. Team Deathmatch checks for an opponent before starting.
- Wait for the group to load, then return to the same lobby after a match. The host can change arenas and modes between rounds.
- Keep scores, results and career stats separate for players with identical callsigns.
- Adjust camera shake in Settings or while paused. New Retina Mac profiles start at 40% render scale and 2× MSAA.
- Include license notices in desktop packages and keep the unsigned Mac ZIP out of future releases. Mac players install from the signed DMG.

## [0.4.7] - 2026-12-14

### Audio and immersion

- Follow the fans and coolant hiss through Bio-Vault, hear the conveyor and hot pours in Foundry 09, and pass crackling wrecks in Sector 7 Ruins. Turn or move away and the sound moves with its source.
- Drop below Deadlock Bridge to hear the river rise and the burning convoy recede. Echoes also change under the Sector 7 overpass, in Bio-Vault service corridors and on the Foundry catwalks.
- Hear a light harness rustle as you move, quieter steps when crouching and a heavier landing after a longer fall.
- Menu selections and deployment now have distinct sounds. Fixed an audio cleanup error when quitting during a match.

## [0.4.6] - 2026-12-14

### HUD and menus

- Preview all four arenas and your rotating operator in the new deployment menu. Pick a thumbnail or use the Arena selector, then press Deploy. Quick Play goes straight to Sector 7 Ruins.
- Open Multiplayer for hosting, joining and public servers. Customize returns to mission setup without leaving a lobby.
- Compact corner panels give you more room to see the arena. Health changes color at 25 HP, and the reserve count is smaller than the current count.
- Press Esc or Start to see keyboard or controller shortcuts beside the graphics settings. The live scoreboard and results have larger rows, and long ties wrap inside the panel.

## [0.4.5] - 2026-12-14

### Characters and animation

- Resistance operators have amber wraparound visors, respirators and layered field gear. Biomechs have red sensor arrays, articulated armor and distinct Enforcer and Juggernaut silhouettes.
- Feet follow forward, backward and sideways movement. Remote players bend their knees to crouch. Hands follow the held prop through movement, aiming and recovery. Characters buckle at the knees and settle onto their backs when defeated.
- Shared meshes reduce draw calls in groups. Cosmetic choices retain the same movement, health and hit regions.

### Fixed

- The menu now shows the installed game version.

## [0.4.4] - 2026-12-14

### Four rebuilt arenas

- **Deadlock Bridge** crosses a burning waterfront. Look for a stranded taxi, a wrecked convoy and broken suspension cables above the wet highway. The lower catwalks have new service pipes, lights and views of the harbor.
- **Sector 7 Ruins** has a derailed train above the north station, shattered factories, smoking wrecks and a rain-soaked road under the overpass.
- **Foundry 09** runs a night shift with a pouring ladle, cooling bath, moving trays and hydraulic presses.
- **Bio-Vault** has a leaking server lab, frosted cryo vessels, a central containment iris and distinct east and west service corridors.

### Graphics and performance

- Choose Quality, Balanced or Performance, or tune 3D render scale from 40% to 100% and adjust anti-aliasing. Preview changes in Settings or during a match from the pause menu. The HUD stays sharp at lower 3D resolutions.
- Enable the optional FPS counter to check performance. Existing profiles keep their original graphics defaults. For high-resolution Apple M2 displays, try 40% scale with 2× MSAA.

### Match results

- Fixed scoring and results for players who share a callsign, including a player named Quickdraw.

## [0.4.3] - 2026-12-14

### Fixed & Improved (All 5 P2 Findings)
- **Animated Reload Interactions, Synced Remote Weapons & Ownership Extraction (#31)**:
  - Replaced whole-model tilt reloads with multi-stage first-person hand, magazine, and bolt/slide animations that cancel cleanly on swap or death.
  - Synchronized all 7 remote operator weapon silhouettes on `CharacterRig` while keeping hitboxes unchanged.
  - Extracted `scripts/world_marker_projector.gd` and `scripts/smoke_manager.gd` with 29 new unit assertions in `tests/test_v043_p2_polish.gd`.
- **Worker/Node Relay Parity, Docs Sync & Bundled License Notices (#30)**:
  - Added bounded streaming request body limits and per-IP quota expiry pruning to `relay-server/worker.js` plus a shared Node/Worker behavioral contract suite (`relay-server/test_contract.js`) in CI.
  - Synchronized `CHANGELOG.md`, `docs/CHANGELOG.md`, `docs/index.md`, `README.md`, and `project.godot` (tested on Godot 4.7.2, compatible with 4.3+).
  - Recorded SHA-256 digests for all 12 Poly Haven textures in `THIRD_PARTY_LICENSES.md` and bundled `LICENSE`, `THIRD_PARTY_LICENSES.md`, and font OFL notices into macOS, Windows, and Linux packages.

## [0.4.2] - 2026-12-14

### Fixed & Improved (All 8 P1 Findings)
- **Host Movement Authority, Confirmed Hits, Material Impacts, Confirmed Cues & Tactical AI (#29)**:
  - Host now validates movement using real host elapsed time + collision bounds and broadcasts sequenced authoritative snapshots to observers.
  - Remote hitmarkers, armor-break audio, kill cues, and bot hit-flashes now reconcile from host-confirmed combat results (zero premature or duplicate cues).
  - Resolved unified collider/armor impact materials (`metal`, `concrete`, `armor`, `flesh`, `rubble`) across sparks, dust, decals, and impact audio.
  - Restricted remote gunfire/explosion/grenade presentation RPCs to host-accepted actions, improved bot corner/cover chase steering, and upgraded wave spawn selection to prefer unseen unoccupied spawns.
- **Bodycam World Marker Alignment, CI Asset Probe & Dynamic Web Downloads (#28)**:
  - Applied inverse radial distortion to world-projected HUD anchors when bodycam postprocessing is enabled while keeping the center crosshair fixed.
  - Added `tests/test_assets_and_audio.gd` (verifying all 12 Poly Haven 1K PBR textures, 9 audio buses, 91 OGG clips, and 30 synthesized fallbacks) plus strict Godot error gating in `tests/run_all.sh` and CI.
  - Replaced stale hardcoded fallback download links on `biomechwar.kodade.com` with dynamic GitHub release asset matching and automated version stamping.

## [0.4.1] - 2026-12-14

### Fixed (P0 Security & Integrity)
- **Unified Host Combat Authority (#27)**:
  - Host now resolves multiplayer shots, damage, hit regions, ammo, cooldowns, and projectile impacts authoritatively for both players and bots via `scripts/combat_authority.gd`, rejecting forged or invalid client claims.
  - Added 64-assertion `tests/test_combat_authority.gd` plus two-peer co-op verification.
- **Release Tag Provenance & Digest Verification (#26)**:
  - Bound manual `workflow_dispatch` desktop releases to the exact resolved tag commit SHA and verified `APP_VERSION` match before exporting.
  - Sanitized workflow inputs through `env:` blocks and added SHA-256 artifact digest verification before signing and publishing.

## [0.4.0] - 2026-12-13

### Added & Improved
- **CC0 Poly Haven 1K PBR Materials, Arena Props & Adaptive Bodycam Lighting (#22)**:
  - Integrated verified CC0 1K PBR texture sets (cracked concrete, worn asphalt, rusty corrugated iron, rusty metal grating — albedo, normal, roughness, documented in `THIRD_PARTY_LICENSES.md`) with headless-safe procedural fallbacks.
  - Added industrial arena prop dressing, `audio_surface` floor metadata (`concrete`, `metal`, `rubble`) across all four arenas, and adaptive ACES bodycam lighting.
- **High-Detail First-Person Weapons, Articulated Gloves, Ejecting Brass & Muzzle Smoke (#23)**:
  - Upgraded all 7 first-person weapon models (AR-15, MP5, 1911, M870, M24, RPG, Phase-40) with detailed receivers, rails, optics, and articulated tactical gloved hands.
  - Added pooled spinning ejecting brass shell casings / red shotgun hulls, lingering muzzle smoke puffs, and muzzle flash bursts.
- **Studio Audio Pack, Reverb Bus Layout, Surface Footsteps & 2029 Arena Ambience (#25)**:
  - Added `default_bus_layout.tres` (`Master` limiter, `SFX`/`World` per-arena reverb presets, `Weapons`, `Foley`, `Impacts`, `Feedback`, `Ambience`, `UI`).
  - Shipped 87 mastered multi-variant `.ogg` SFX clips + 4 seamless 2029 arena ambient battleground loops (2.6 MB total) with procedural fallback and instant silent headless startup, plus surface-aware footsteps for players and bots.
- **Articulated Human & Biomech Character Rigs (#24)**:
  - Upgraded Human Resistance operators (tactical helmet with amber visor, plate carrier, pads, gloves) and Standard/Enforcer/Juggernaut Biomech silhouettes while preserving combat telegraphs and identical competitive hitboxes.

## [0.3.2] - 2026-12-13

### Fixed
- **Decisive FFA Results Screen, Remote Footsteps, Pause Focus & Spawn Orientation (#20)**:
  - Fixed the typed-array error (`hud.gd:2748`) that prevented decisive Free-for-All wins from opening the end-of-match results panel.
  - Wired remote human player movement to 3D spatial footsteps (`AudioManager.play_footstep_3d`).
  - Fixed host spawn protection freezing during pause, added explicit controller/keyboard focus when opening the pause menu, oriented multiplayer spawns toward the arena center, and added `tests/test_match_results.gd` covering decisive FFA win, FFA draw, TDM win, Co-op end-of-match, and pause focus.
- **Worker Room Collision Guard, Dedicated Recycle & App Metadata Versioning (#21)**:
  - Prevented Cloudflare Worker room registration from overwriting existing active room codes (`409 Conflict` / retry).
  - Cleared/updated expired room codes in lobby UI on heartbeat expiry, cleanly stopped active matches when dedicated servers recycle to lobby, guarded overlapping room lookup races, prevented solo quick-deploy from silently disconnecting active multiplayer lobbies, and automated desktop `export_presets.cfg` version stamping on release tags.

## [0.3.1] - 2026-12-13

### Added & Fixed
- **Complete Amber-Visor Brand Icon Rollout (#16)**:
  - Regenerated macOS `icon.icns`, Windows `icon.ico`, GitHub social card (`github-social-1280x640.png`), and docs emblem/favicon from the new amber-visor helmet icon, and updated `project.godot`, `mkdocs.yml`, `docs/DESIGN.md`, and `README.md`.
- **Multiplayer Integrity, Spawn Protection & Dedicated Auto-Start (#19)**:
  - Fixed remote players losing half their spawn protection timer on respawn.
  - Added host-side validation on client damage claims (alive state, range, LOS, rate limit) and movement transform sanity clamping, enforced host authority on session effects & pickups, and fixed dedicated-server auto-start after post-match lobby recycling.
- **Spatial Bot Audio, Cover-Aware Explosions, Smoke Concealment & Weapon Timing (#17)**:
  - Wired bot gunfire and tier-specific footsteps to 3D spatial audio (`AudioManager.play_3d`).
  - Suppressed enemy world/radar markers when occluded by active smoke volumes.
  - Made frag grenades, rockets, and flashbangs respect solid cover via LOS raycasts and replicated remote explosive visuals/audio to all peers.
  - Made fire-rate accumulation and viewmodel motion frame-rate independent and cancelled active reloads cleanly on weapon swap or death.
- **Browser Lock States, TDM Scoreboard, Post-Match Focus & FFA Ties (#18)**:
  - Disabled/labelled JOIN in the Public Server Browser for locked/full matches (`joinable == false`).
  - Added explicit controller/keyboard focus on match completion, made full 8-player TDM scoreboards scrollable so Exit stays visible at `1280×720`, cancelled stale room lookups on cancel/solo deploy, added clean FFA tie/draw detection, and isolated `user://profile.cfg` across all regression tests.

## [0.3.0] - 2026-12-13

### Added & Improved
- **Tactical Bodycam 3D Visual, Shader & Lighting Overhaul (#15)**:
  - Added cached procedural PBR texture & material library (`scripts/pbr_materials.gd`) with `FastNoiseLite` albedo, normal, and roughness maps (cracked concrete, wet scuffed floors, rusted steel, brushed gunmetal, tactical Kevlar, gloved hands) applied across all four arenas, weapons, and character rigs.
  - Added full-screen tactical bodycam post-processing shader (`shaders/bodycam_post.gdshader`) with wide-angle lens distortion, edge chromatic aberration, CMOS grain, cold tactical color grading, vignette, chest-cam `REC ●` OSD, and a live **Bodycam Filter** Settings toggle (enabled by default).
  - Upgraded first-person camera physics (weapon inertia/sway, chest-mount stride roll, muzzle-flash lighting kick), multi-part weapon & gloved hand detail, shadow-casting weapon-mounted tactical flashlight, arena environmental dressing, and bullet impact scorch decals.
  - Fixed top-bar HUD overlap at `1280×720` and restored clear visible borders on unchecked Settings & Menu checkboxes.
- **Tactical Website Redesign & Auto-Updating Downloads (#14)**:
  - Redesigned `web/` (`biomechwar.kodade.com`) with a dark 2029 tactical bodycam aesthetic, OS-aware hero download CTA, dynamic GitHub Latest Release resolution (with `v0.2.3` fallback), and live room-server telemetry.

## [0.2.3] - 2026-12-13

### Added & Improved
- **Performance Pooling, Pellet Batching & Non-Blocking Startup (#13)**:
  - Pooled high-frequency impact FX with shared immutable meshes/materials and capped simultaneous dynamic impact lights in `fx_manager.gd`.
  - Batched multi-pellet shotgun cosmetic tracers, impact FX, and remote tracer RPCs in `weapon_manager.gd` while preserving per-pellet hit detection.
  - Skipped unnecessary procedural audio synthesis on headless/dedicated servers in `audio_manager.gd` and made UPnP worker teardown non-blocking on the main thread (`upnp_helper.gd`).
- **Shared `ArenaSession` Refactor & Bounded HUD Radar (#12)**:
  - Extracted duplicated player/bot spawning, team assignment, networking lifecycle, and pickup construction across all four arenas into `scripts/arena_session.gd` (~1,200 lines of duplication removed).
  - Throttled HUD radar group scans to a bounded 15 Hz rate in `scripts/hud.gd`.
- **Automated Headless Godot Regression Suite & CI Gate (#11)**:
  - Added unified `tests/run_all.sh` and `.github/workflows/ci.yml` running relay smoke tests, JS/shell checks, headless Godot import, headshot/pickup hit-region tests, bot targeting/FFA tests, 720p menu & arena spawn tests, crouch/controller/8-player dedicated tests, and 2-peer ENet co-op net tests on every PR.
- **Atomic Signed Release Workflow, Live Web Polling & Quick Play Onboarding (#10)**:
  - Updated `.github/workflows/release-desktop.yml` to stage releases as Drafts with release notes extracted from `docs/CHANGELOG.md` and publish atomically only after macOS & Windows signing jobs succeed.
  - Added bounded-timeout, visibility-aware 30s health polling to `web/app.js`.
  - Surfaced a 1-click **Quick Play** action alongside **Multiplayer** and **Customize** in `scripts/main.gd`.

## [0.2.2] - 2026-12-13

### Added & Fixed
- **Crouch Hitbox & Stance Sync, Controller Feel & Smart Respawns (#8)**:
  - Fixed gamepad grenade bindings to target the active `quick_*` actions used by `WeaponManager`.
  - Synchronized crouch collision capsule height, head hit-region height, remote rig stance, and overhead ceiling clearance checks.
  - Preserved analog left-stick magnitude (no full-speed normalization on gentle tilt), upgraded camera/FOV transitions to frame-rate-independent exponential smoothing, and added configurable camera shake/motion intensity (`camera_shake_scale`).
  - Upgraded respawn selection to score candidate spawns by line-of-sight safety, occupancy, recent death avoidance, and distance balance.
- **Replicated Smoke Volumes & 3D Spatial Combat Soundscape (#7)**:
  - Host-owned smoke volumes now replicate reliably across all connected peers and register in the `"smoke_volume"` group so bot LOS respects active smoke clouds.
  - Added pooled `AudioStreamPlayer3D` spatial playback for remote gunfire, explosions, footsteps, distinct bot-tier movement signatures, and separate armor hit / armor break / elimination audio cues.
- **Enemy Telegraphs, Bot Perception, FFA Targeting & Wave Pacing (#9)**:
  - Added readable pre-attack acquisition poses, emissive attack telegraphs, directional hit flinches, post-burst recovery poses, heavier Juggernaut stride weight, and local presentation hitstop.
  - Fixed FFA bots so they fight other bots as well as humans, prioritized visible threats over closer occluded targets, invalidated cached LOS on target switches, respected active smoke volumes, and decoupled tactical difficulty from excessive HP sponging.
  - Structured Co-op wave pacing with clear tier introductions, pressure/recovery rhythm, upcoming wave composition summaries during intermissions, and Juggernaut boss phase shifts.
- **Player-Relative Team Identity & Arena Silhouette Contrast (#6)**:
  - Unified player-relative friendly/enemy colors across world callsigns and radar regardless of cosmetic faction, with colorblind-friendly radar shapes (ally vs enemy).
  - Tuned fog density, lighting contrast, and Low/Medium/High atmospheric quality presets across all four arenas (including Bio Vault fog balance) so character silhouettes stay readable.

## [0.2.1] - 2026-12-13

### Fixed
- **Multiplayer Co-op Wave Replication & Squad Lives (#5)**:
  - Host now reliably replicates wave bot spawns, state updates, and despawns to all connected clients (eliminating `Node not found` RPC errors).
  - Non-host client deaths now atomically deduct shared squad lives on the host and replicate the respawn/defeat outcome to all peers.
- **Host-Authoritative Combat, Scoring & Stable Entity IDs (#5)**:
  - Restricted combat resolution, scoring, and match-end RPCs to host authority so clients cannot spoof damage, kills, or match outcomes.
  - Replaced callsign-based scoreboard keys with stable peer/entity IDs and automatic visual disambiguation for duplicate callsigns (e.g. `OPERATOR #2`).
- **Zero-Config Public Address, Room Ownership Auth & Dedicated Lifecycle (#3)**:
  - Preserved explicit and UPnP-discovered public addresses across `_reset_peer()` and heartbeat metadata allowlists.
  - Enforced private `host_token` ownership on room heartbeats/updates/deletes, request size caps, and per-IP registration quotas across both `relay-server/server.js` and `relay-server/worker.js`.
  - Added explicit dedicated-server match states (`LOBBY` / `LOADING` / `PLAYING` / `POST_MATCH`), automatic post-match lobby recycling, and full 8-player dedicated capacity.
- **Headshot Hit-Regions, Pickup Collision Layers & Honest Hitmarkers (#4)**:
  - Separated movement collision from dedicated headshot/body damage regions so horizontal headshots register reliably across all player cosmetics and bot tiers.
  - Moved pickups onto a dedicated non-combat collision layer (disabled while respawning) so inactive pickups never intercept bullets, made pickup claims host-authoritative, and tied hitmarkers to accepted damage.
- **720p Menu Layout, Browser Error Recovery & 8+ Player Spawns (#2)**:
  - Added a scrollable selector panel with a sticky Deploy/Settings footer and initial keyboard/controller focus so the Start Menu fits cleanly at `1280×720` across all modes.
  - Fixed Public Server Browser error/timeout handling so Refresh always recovers cleanly.
  - Expanded all four arenas (`Sector 7 Ruins`, `Bio Vault`, `Deadlock Bridge`, `Foundry 09`) to 10 distinct validated spawn points.
- **macOS `.app` Notarization & Stapling (#1)**:
  - Desktop release workflow now notarizes, staples, and validates `BioMech War.app` before DMG packaging and fails loudly if Apple notarization credentials are missing.

## [0.2.0] - 2026-12-12

### Added
- **Automatic UPnP NAT Port Mapping (`scripts/upnp_helper.gd`, `scripts/network_manager.gd`)**:
  - Non-blocking background `UPNP` discovery automatically maps UDP port `7777` on home routers and registers the host's external public IP with the `S7-XXXX` Room-Code Server — enabling zero-config internet play with friends without manual router port forwarding (with automatic unmap on lobby exit and clean LAN fallback).
- **Live Public Server Browser (`relay-server/worker.js`, `relay-server/server.js`, `scripts/room_code_client.gd`, `scripts/main.gd`)**:
  - Added `GET /rooms` public server directory API (keeping private room codes hidden while listing active public matches with host/server name, map, game mode, bot difficulty, live player count `X/8`, dedicated badge, and internet-ready indicator).
  - Added an in-game **PUBLIC SERVERS** modal with live Refresh and 1-click **JOIN**, a **"List in Public Server Browser"** host toggle, live **NAT / UPnP Status** pill, and `--public` / `--server-name <name>` CLI flags for `--dedicated-server`.
- **Multiplayer HUD Status & Disconnect Handling (`scripts/hud.gd`)**:
  - Compact top-right `NET: HOST / CLIENT` connection badge during multiplayer matches plus a clean host-disconnect banner if the host leaves mid-match.
- **Automated Windows Authenticode Signing (`.github/workflows/release-desktop.yml`)**:
  - Every `v*` release now automatically signs & timestamps `BioMechWar.exe` via **Azure Artifact Signing** alongside Apple Developer ID signing & notarization for macOS.

## [0.1.9] - 2026-12-12

### Added
- **Bot Difficulty Presets (`scripts/game_config.gd`, `scripts/biomech_bot.gd`, `scripts/network_manager.gd`, `scripts/main.gd`)**:
  - Choose **Recruit (Easy)**, **Veteran (Standard)**, or **Terminator (Brutal)** in the Start Menu & Multiplayer Lobby (host-synced live to all clients, persisted to `user://profile.cfg`, plus `--difficulty recruit|veteran|terminator` CLI flag for dedicated servers).
  - Dynamically scales bot HP, armor, weapon damage, shot spread, reaction delay, burst cooldown, and movement speed (stacking cleanly with Co-op Enforcer and Juggernaut Boss tiers).
- **Full Gamepad / Controller Support (`scripts/game_config.gd`, `scripts/player.gd`, `scripts/weapon_manager.gd`, `scripts/hud.gd`)**:
  - Standard dual-stick FPS layout: Left Stick move, Right Stick aim with radial deadzone + smooth response curve + ADS/Scope multipliers, `RT` fire, `LT` ADS, `A` jump, `B` crouch, `L3` sprint, `X` reload, `LB/RB` cycle unlocked weapons, `D-Pad` flashlight & grenades, `Back` scoreboard, `Start` pause.
  - Added **Gamepad Sensitivity**, **Stick Deadzone**, and **Invert Look Y** (applies to both gamepad and mouse) to the **SETTINGS** modal, live controller connection status, subtle controller rumble feedback on fire/damage, and dynamic HUD control prompts (`[D-UP] LIGHT` / `[X] RELOAD` / `[LB/RB] SWAP`).

## [0.1.8] - 2026-12-12

### Added
- **Co-op Wave Survival Mode (`scripts/wave_director.gd`, `scripts/match_manager.gd`, `scripts/game_config.gd`, `scripts/main.gd`)**:
  - New **Co-op Wave Survival (10 Waves)** game mode playable solo or 2–8 player multiplayer across all 4 arenas (`Sector 7 Ruins`, `Foundry 09`, `Sub-Level Bio-Vault`, `Deadlock Bridge`), plus `--mode coop` for dedicated servers.
  - Shared **Squad Lives** pool (replenished `+1` every wave cleared) and **6-second Resupply Intermissions** that heal all surviving operators (`+40 HP`, `+25 Armor`) between waves.
  - Lifetime **Best Wave** stat persisted to `user://profile.cfg` and displayed in the Start Menu Operator Profile card.
- **Escalating Biomech Enemy Tiers & Boss Waves (`scripts/biomech_bot.gd`)**:
  - **T-800 Standard**, **T-850 Enforcer** (1.18× scale, 175 HP / 90 Armor, 4-round bursts), and **T-900 Juggernaut Boss** (1.42× scale, 380 HP / 180 Armor, 5-round heavy plasma bursts) deployed on **Wave 5 Boss Wave** and **Wave 10 Final Assault**.
- **Co-op Wave HUD (`scripts/hud.gd`)**:
  - Top-center live **WAVE X / 10 | HOSTILES | SQUAD LIVES** bar (and intermission countdown) plus animated center-screen **Wave / Boss Warning** banners.

## [0.1.7] - 2026-12-12

### Added
- **Team Deathmatch — Resistance vs. Biomech (`scripts/game_config.gd`, `scripts/match_manager.gd`, `scripts/network_manager.gd`, `scripts/main.gd`)**:
  - Select **Free-For-All (25 Kills)** or **Team Deathmatch (35 Kills)** in the Start Menu and Multiplayer Lobby (host-synced live to all clients, plus `--mode tdm|ffa` CLI flag for dedicated servers).
  - Choose **Resistance (Blue)** or **Biomech (Crimson)** with automatic team balancing for joining peers, optional **Friendly Fire** toggle, `[RES]` / `[BIO]` lobby roster badges, and profile persistence in `user://profile.cfg`.
- **Allied & Enemy Team AI Bots (`scripts/biomech_bot.gd` + all 4 arena maps)**:
  - In TDM, bots split evenly across Resistance and Biomech (giving solo players allied Resistance units fighting alongside them against Biomech units for balanced 3v3 firefights).
  - Resistance bots wear Human Resistance gear and fire cyan-blue bolts; bots target opposing players and opposing bots while respecting the Friendly Fire setting.
- **TDM HUD, Radar & Scoreboard (`scripts/hud.gd`, `scripts/player.gd`)**:
  - Top-center live **RESISTANCE vs. BIOMECH** score banner (`FIRST TO 35`).
  - Team-colored **Motion Radar** (cyan-blue teammate blips vs. crimson enemy blips), team-colored overhead callsigns on remote players, two-team **Tab Scoreboard**, and team Victory/Defeat screens.
- **Automated macOS Developer ID Signing & Apple Notarization CI (`.github/workflows/release-desktop.yml`)**: Every `v*` release automatically builds, signs, notarizes, staples, and attaches `BioMechWar-<tag>-macOS-signed.dmg` on GitHub Actions.

## [0.1.6] - 2026-12-12

### Added
- **Persistent Operator Profile (`scripts/profile_manager.gd`)**: Automatically saves Callsign, Character, Skin, Starting Primary, Preferred Map, Matchmaker URL, Mouse Sensitivity, Master Volume, FOV, Fullscreen, and lifetime Career Stats (`Kills`, `Deaths`, `K/D`, `Wins`, `Matches`, `Last Map`) to `user://profile.cfg`.
- **Continue Last Deploy & Settings Menu (`scripts/main.gd`)**: One-click **CONTINUE LAST DEPLOY** button for returning operators, compact Career Stats readout, and a live **SETTINGS** modal (Mouse Sensitivity, Master Volume, FOV, Fullscreen).
- **In-App Auto-Update Alert (`scripts/update_checker.gd`)**: Non-blocking GitHub release check on Start Menu launch that shows a clickable **UPDATE AVAILABLE** banner linking straight to `https://biomechwar.kodade.com/#download`.
- **Tactical Flashlight (`L`)**: Camera-mounted cool white-blue `SpotLight3D` starting ON at deploy, toggleable anytime with `L`, with live HUD indicator.
- **2.5s Spawn Protection**: Brief spawn/respawn shield blocking insta-kills, paired with an ice-blue `SPAWN SHIELD` HUD indicator.
- **Directional Damage Indicator & Motion Radar (`scripts/hud.gd`)**: Glowing crimson directional hit arcs around the crosshair, circular top-left tactical motion radar showing enemy blips and pickups relative to player facing, and a live under-crosshair reload progress bar.
- **In-Game Brand Kit Integration**: Wired desktop app icons (`icon.svg`, `icon.icns`, `icon.ico`), self-hosted Chakra Petch / Inter / JetBrains Mono fonts, and Night/Steel/Signal palette across Start Menu and HUD.

### Changed
- **Night Visibility Polish**: Tuned ambient steel-blue lighting, moonlight key energy, shadowless opposite rim lights, and lighter fog density across all 4 arena maps (`Sector 7 Ruins`, `Foundry 09`, `Sub-Level Bio-Vault`, `Deadlock Bridge`) for crisp target readability while keeping the 2029 night atmosphere.

## [0.1.5] - 2026-12-12

### Added
- **M870 Tactical Shotgun** (Slot `7`, selectable Starting Primary): 8-pellet hitscan spread with distance falloff, 6-shell tube, multi-part 3D viewmodel, and synthesized shotgun boom + pump audio.
- **M24 Precision Sniper Rifle** (Slot `8`, selectable Starting Primary): 85 body / 170 headshot damage, 4× scoped FOV zoom with 0.35× aim sensitivity, resolution-independent HUD scope overlay, and synthesized supersonic crack audio.
- **Phase-40 Plasma Rifle** (Slot `9`, unlocked alongside RPG-7 on Power Crates): Terminator-inspired biomechanical energy rifle firing glowing cyan `projectile_plasma.gd` bolts, 0–100% heat gauge with 2.2s overheat lockout, and sci-fi plasma audio.
- **Smoke Grenade** (Slot `0` / `F`): Physics-thrown canister (`projectile_smoke.gd`) deploying a dense 10-second billowing tactical smoke cloud with pressurized hiss audio.
- Updated multiplayer lobby roster validation in `NetworkManager` to display `M870` and `M24` primaries cleanly.

## [0.1.4] - 2026-12-12

### Added
- **Foundry 09** (`scenes/foundry_09.tscn` + `scripts/foundry_09.gd`): 56×56m cybernetics assembly plant with overhead skylights, 4m steel catwalks + 24° ramps, molten assembly vats, conveyor beams, steam/warning lights, central RPG pedestal, and 5 routed Biomech bots.
- **Sub-Level Bio-Vault** (`scenes/bio_vault.tscn` + `scripts/bio_vault.gd`): 48×48m underground research bunker with server racks, glowing cyan cryo-tubes, flickering crimson emergency lights, flanking corridors, central RPG/Vest containment chamber, and 5 routed bots.
- **Deadlock Bridge** (`scenes/deadlock_bridge.tscn` + `scripts/deadlock_bridge.gd`): 76×38m collapsed night highway span with sweeping searchlight, burnt convoy cover, long AR-15 sightlines, under-bridge flank catwalks + ramps, fall rescue, and 5 routed bots.
- **MapRegistry & Synced Map Selector** (`scripts/map_registry.gd`): Start Menu & Multiplayer Lobby Arena Map dropdown (Host pick syncs live to all connected clients), dynamic map name in HUD, dynamic Play Again reload, and `--map <id>` CLI flag for `--dedicated-server`.
- Auto-synced `CHANGELOG.md` published to `https://biomechwar.kodade.com/docs/CHANGELOG/`.

## [0.1.3] - 2026-12-12

### Added
- Official landing page at `https://biomechwar.kodade.com/` with live `/health` Room-Code Server status, OS-aware download buttons, and Open Graph (`1200x630`) social share card.
- Complete **BioMech War Brand Kit** (Night/Steel/Signal palette, self-hosted Chakra Petch / Inter / JetBrains Mono fonts, SVG/PNG/desktop/web/social assets).
- Branded MkDocs documentation site hosted live at `https://biomechwar.kodade.com/docs/`.
- GitHub Actions workflow building standalone **macOS**, **Windows**, and **Linux** desktop apps on every `v*` release tag.
- Apple Developer ID (`7J7BA9AK78`) signed macOS `.dmg` (`scripts/sign_macos_dmg.sh`).
- GNU AGPL-3.0 `LICENSE` and open-core licensing documentation (`© 2026 ContractorKeith`).
- Serverless Cloudflare Workers + KV deployment for `https://biomechwar.kodade.com` (`relay-server/worker.js`).

### Changed
- Transferred repository to public `Kodade/biomech-war` organization.
- Default Room-Code Server URL set to `https://biomechwar.kodade.com`.
- Enabled ETC2 ASTC VRAM compression in `project.godot` for macOS Universal exports.

## [0.1.2] - 2026-12-12

### Added
- **Milestone 6:** Zero-dependency Node.js `S7-XXXX` Room-Code Matchmaker (`relay-server/server.js`) with Docker & Fly.io deployment files.
- `RoomCodeClient` (`scripts/room_code_client.gd`) and copyable `ROOM CODE: S7-XXXX` lobby banner + **JOIN BY CODE** UI.
- Headless `--dedicated-server` CLI hosting mode in `NetworkManager`.
- Godot 4 desktop export presets (`export_presets.cfg`), `scripts/build_desktop.sh`, and `docs/DEPLOY.md`.

## [0.1.1] - 2026-12-12

### Added
- **Milestone 5:** 2–8 player Godot ENet Host-and-Join multiplayer (`NetworkManager` on UDP port `7777`).
- 3-column Start Menu with Callsign, Host/Join IP, Biomech Bot toggle, and live Lobby Roster.
- Remote Man/Woman & Human Resistance / Biomech Infiltrator 3D avatars with callsign labels and headshot hitboxes.
- Synced weapon tracers, networked damage/kills, host-authoritative Biomech bots, synced pickups, and live multiplayer scoreboard.

### Fixed
- Increased Start Menu base and panel font sizes for readability on HiDPI/Retina displays.
- Replaced `SceneTreeTimer` lambdas with node-owned `Timer` children to eliminate freed-capture errors on scene switch.

## [0.1.0] - 2026-12-12

### Added
- **Milestones 1–4:** Initial playable release of **BioMech War** in Godot 4.
- **Sector 7 Ruins (2029 Future-War Night):** Cold blue moonlight, volumetric fog, sweeping searchlight, broken highway overpass, crimson-lit bunker tunnel, and wreckage props.
- **Starter Arsenal:** AR-15, MP5, 1911 .45, RPG-7, Frag Grenade, Flashbang, Bulletproof Vests (+100 Armor), and Ammo Crates with multi-part PBR 3D viewmodels and `.glb` override hooks.
- **Procedural Audio & FX:** Runtime-synthesized 16-bit PCM `AudioManager`, `FxManager` sparks/explosions, recoil/reload tilt, 4-line dynamic crosshair bloom, and kill feed.
- **Articulated Characters:** Cosmetic Man/Woman + Human Resistance / Biomech Infiltrator rigs (equal hitboxes & speed for fair PvP) with live rotating 3D menu preview.
- **Smart Biomech AI & Match Loop:** 4-state T-800 AI (`PATROL`, `CHASE`, `ATTACK`, `STUNNED`), 10-minute / 25-kill `MatchManager`, Hold-`Tab` scoreboard, 3s respawn countdown, pause menu, and Victory/Defeat summary.
