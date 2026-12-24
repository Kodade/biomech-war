# BioMech War — Milestone Roadmap & AI-Teaching Playbook

## Desktop feature roadmap · 21 December 2026

**Desktop baseline for this plan (v0.9.3).** The game prepares weapon models during deployment to reduce first-swap delays. Four night arenas support Free-for-All (FFA), Team Deathmatch and ten-wave co-op. Solo players can fight bots. See the [changelog](CHANGELOG.md) for release details.

**Multiplayer follow-up.** Automated checks cover local rematches and simulated network problems. Two consecutive live rematches across households remain open for [player feedback](PLAYING_MULTIPLAYER.md#cross-household-feedback).

**Also included** are Sector 7 Practice, local kits, controls, comfort, graphics tuning, round presets and Field Trials. Everything below marked as a proposal needs playtesting before expansion. Iterations describe order, with no release dates attached.

### Short term · next 1–2 iterations

#### Realism follow-up for v0.9.1

**Verification record.** The [reviewed build](https://github.com/Kodade/biomech-war/tree/5c42e61) already has the new hands, moving reload, optics and arena lighting. 19 of 21 original checks are verified. See the [results and remaining checks](https://github.com/Kodade/biomech-war/blob/main/docs/features/realism/follow-up.md). The original criteria below retain the baseline observations.

Use Godot 4.7.2. Record the commit, arena, faction, resolution, 3D scale, frame rate and input sequence for each comparison. Use fixed steps to compare poses and a real clock to measure stalls. Repeat with [the previous presentation](DESKTOP_APPS.md#restore-the-previous-look) as a control. Keep videos outside Git and attach small stills, timing tables and test results to the change.

##### 1. Give each throw one visible object

- [x] **Reproduce.** In solo Bio-Vault as Resistance, equip the last frag in slot 5. At 60 Hz press on tick 1 and release on tick 2. Count stock, world projectiles and visible hand meshes each tick. Stock fell from one to zero once. The grenade was 6.22 m away at tick 22 while a second canister was still in the glove. The glove emptied at tick 23.
- [x] **Fix the handoff.** Trace `_fire_once`, `_quick_tactical` and `_throw_grenade` in `scripts/weapon_manager.gd`. The projectile launches immediately. In `scripts/realism/throwables.gd`, `pose` currently keeps the canister through 39% of a 0.9 s cycle. Stage the ready pose before input. Hide the held mesh on the accepted throw tick and let the empty hand follow through. Use a short gesture for quick throws. Match the airborne silhouette to the held prop while retaining the warning cue.
- [x] **Protect combat timing.** Keep the host's launch tick, origin, velocity, fuse, collision, damage, cooldown and inventory rules. Never delay launch to match the hand. Preserve existing remote visibility and messages. Verify the thrower's view and the authoritative count separately on host and client.
- [x] **Prove it.** In `tests/test_throwables.gd` and `tests/throwable_visibility.gd`, check actual visible geometry before and through release. Reject a deliberately doubled frame and a missing stocked model. Update the quick-throw expectations in `tools/realism/performance/{probe.gd,verify.py,test_replay.py}` together. Require one debit, one launch, zero overlapping copies and a restored weapon. Resupply before a second equipped lap. Cover both rigs, equipped and quick paths where supported, frag, flash, smoke, Echo and Arc in their modes. Include a close wall, empty inventory, resupply, swap and death.

##### 2. Remove the first weapon-switch pause

- [x] **Reproduce.** Start Sector 7 Practice in three fresh processes per presentation, alternating order. Match the M2 Air diagnostic at 1280 × 720, 40% 3D scale and 2× MSAA. Fire after spawn protection. Cycle slots 2 → 3 → 7 → 8 → 1 four times, reload the scene and repeat. Separate the first process launch from later deployments and repeat swaps.

    | First switch | v0.9.1 frame | Previous presentation |
    | --- | ---: | ---: |
    | MP5 | 67–75 ms | 19.7–20.5 ms |
    | M870 | 98–142 ms | 17.5–18.9 ms |
    | M24 | 40–58 ms | 16.9–18.8 ms |

- [x] **Locate the cost.** Repeat swaps took about 17 ms. Only 10.6 ms of the worst M870 frame ran inside equip. Use `tools/benchmark_weapons.gd` and the Stage H events trace to separate synchronous assembly, first draw, shader or pipeline preparation and the next frame. Inspect `_refresh_viewmodel` in `scripts/weapon_manager.gd`, `scripts/weapon_models.gd` and the carbine, pump and grip runtimes under `scripts/realism/`.
- [x] **Change one cost at a time.** Trial preparing shared immutable meshes and materials during deployment. Keep skeletons, pose, visibility and mutable materials per instance. Preserve gameplay random sequences, including the seeded shot-spread test. Record startup, first playable frame, first shot, first and repeat swaps, peak memory, p95 and p99. Reject a change that moves the stall into first fire or breaks repeat deployment.
- [x] **Pass the proposed target.** Keep each first switch below 33 ms including the wait for the next frame. Report every run, including outliers. Recheck the separate fullscreen warm target below.

##### 3. Keep a single M24 sight picture throughout aim

- [x] **Reproduce.** Raise slot 8 on the Bio-Vault route. Inspect every frame from 6.87 to 7.07 s at 60 Hz. The mask and rifle overlap on ticks 412–423. At 419 a smaller rim and an off-center red point cross the HUD scope. At 424 the settled view looks correct.
- [x] **Coordinate the transition.** Trace `_set_scoped` and the model visibility update in `scripts/weapon_manager.gd`, `present` in `scripts/realism/grip_runtime.gd` and `_draw_sniper_scope` in `scripts/hud.gd`. Give the HUD sole ownership of the aiming point while active. Fade the ocular glass and `ScopeReticleGlow` separately before they reach center. Blend the housing into the mask, retaining a visible raise. Reverse cleanly on release. Keep the 22° settled view, peripheral coverage, sensitivity and instant scoped accuracy.
- [x] **Prove it.** Extend `tests/test_realism_grips.gd` and `tools/realism/optics/capture.gd` through the entire raise and lowering. At 30, 60 and 120 Hz check rapid taps, reversal halfway, firing, switching and interruption. Test both factions at 720p and 1080p. Require one reticle within one output pixel of the aim point, no crossing rim or ghost dot and a clean return to hip view.

##### 4. Connect the AR-15 trigger finger to firing

- [x] **Reproduce.** Record 170 ticks at 60 Hz on both rigs. Press on tick 6, release on 9 and reload on 38. Log local rotation of `Index1_R` through `Index3_R`, ammunition and ejection. The rifle spent a round with zero index movement before reload. The 1911 fingertip moved 4.01° on its own shot.
- [x] **Animate accepted shots.** Route the accepted AR shot from `_fire_once` to `scripts/realism/rifle_runtime.gd` and `rifle_motion.gd`. Use `_press_trigger` in `grip_motion.gd` as a reference. Press briefly, hold through automatic fire and relax on release. Give reload priority. Clear the pose on interruption, swap or death. Keep dry fire distinct and the charging handle still during cycling. Stagger outer finger release, flatten contact pads and add short folds behind the cuff buckle. Check the thumb and palm under warm and cool lights.
- [x] **Protect the moving reload.** Extend `tests/test_rifle_motion.gd` and `tests/test_rifle_runtime.gd` for single fire, bursts, empty stock and cancellation. Keep locked contacts within 5 mm, the reload at 1.90 s and wrist travel at 3–6 vertical pixels during the 5.37 m walk at 720p. The reviewed build measured 5.29 px. Compare against 5 of 114 ticks below frame for the wrist and 6 for the magazine center. Review at full and quarter speed, with sound off first.

##### 5. Fix dense smoke clipping and measure its cost

- [x] **Reproduce.** In Foundry 09, hold the opening lane on co-op wave 7 with eight active enemies. Renew smoke five metres ahead every six seconds. Inspect the full cloud, puff 7 alone and the cloud without that puff in a diagnostic build. Walk into and out of it. Track the hard diagonal at the camera's near plane.
- [x] **Profile.** In `scripts/projectile_smoke.gd`, measure overlapping transparent draws and GPU time. Trial softening the near-plane intersection and reducing redundant coverage. Keep obscuration, duration, bot sight checks and marker suppression equivalent from inside and outside. Reject any version that makes enemies easier to see through smoke.
- [x] **Compare like runs.** The 90 s diagnostic averaged 31.61 FPS on the previous look and 30.94 on the new one. The new 600 s run averaged 26.19 FPS with p95 of 52.41 ms and p99 of 59.35 ms. Background work overlapped it and no matching long control was recorded. Repeat both 600 s runs under equal idle and thermal conditions. Save minute-by-minute timing and cloud coverage. Report stress separately from ordinary play. Track exit warnings after one and five loads in the same viewport. Seven texture handles in both cases do not establish growth per match.

##### Verification before closing the follow-up

Run from the repository root on a test display with Godot 4.7.2 on PATH or `GODOT` set to its executable. Use a fresh output directory for each capture. The [performance procedure](https://github.com/Kodade/biomech-war/blob/main/docs/features/realism/perf-qa.md) explains dependencies, focus, power, idle time and replay checks. Its runner archives the selected commit. Commit the candidate before measuring it.

```sh
RENDERED_TESTS=1 bash tests/run_all.sh
python3 tests/run_realism_rollback.py --capture
captures=$(mktemp -d)
bash tools/rifle_walk.sh "$captures/hud"
bash tools/rifle_walk.sh "$captures/clean" --clean
qa=tools/realism/performance
python3 "$qa/run.py" smoke --stage H
python3 "$qa/run.py" smoke --stage H --legacy-presentation
```

Run each fullscreen measurement separately on an idle M2 Air. Let the machine cool and repeat each command with `--legacy-presentation`. The short smoke commands above only check the instrumentation.

```sh
rev=$(git rev-parse HEAD)
python3 "$qa/run.py" events --revision "$rev" --stage H --acceptance
python3 "$qa/run.py" warm --revision "$rev" --stage H --acceptance
python3 "$qa/run.py" stress --revision "$rev" --stage H --acceptance
```

- [x] **Performance and fallback.** Require each of three fullscreen Foundry five-bot runs to reach ≥59 FPS and p95 ≤20 ms after 15 s warmup and 60 s measured at 40% scale and 2× MSAA. Track the ten-minute smoke goal separately. Confirm the legacy flag wins if both flags are passed, settings survive restart and missing assets fall back safely.
- [x] **Walking and visibility.** Walk both directions through Bio-Vault and the four updated arenas. Check target contrast across thresholds, cover, impact marks and sightlines. Compare white and pink reticles, regular and bold, at 40%, 50%, 67% and native scale. Check reduced motion and zero shake. Observe a remote rifle walk, crouch, turn and pistol return at 2, 13 and 20 m on level ground and slopes. Inspect high knee lift and planted boots at slow speed. A tracer can suggest a raise but cannot confirm silent aim. Keep all four cosmetics identical in hitbox, HP, movement and reach.
- [ ] **Five fresh viewers.** Alternate AB and BA order. Show each clean 15 s clip once at normal speed with identical sound and hidden controls. Ask what happened in the reload and which weapon weight they preferred. Record answers, lost tracking and discomfort before revealing the key or showing HUD footage. Stop for discomfort. At least four of the same five must both explain the reload unaided and prefer the new weight. Investigate unresolved issues and record retests separately.
- [ ] **Live play.** Test mouse and physical controller, including signed Windows gameplay. Record missed shots and tracking issues. Retain all 12 automated map and mode cases with network delay and loss. Then play [two consecutive matches across households](PLAYING_MULTIPLAYER.md#cross-household-feedback) in one lobby without rejoining. Compare scores and returns to the lobby on each machine. Record remaining gaps explicitly.

#### First deployment

Choose **Practice / Sector 7** while offline. Follow the distance and UP/DOWN markers to the west vest, tunnel ammo and overpass power crate. Jump at the ramp edges. One Recruit joins when you take the crate. Fire the RPG-7 from a safe distance, then switch to the Phase-40, fire a short burst and release to cool. Respawning keeps your progress. The route aims for about 90 seconds and has no match timeout. Retry, return to the menu or launch **Skirmish** from the finish. Skirmish uses the selected bot difficulty for solo Sector 7 FFA, up to four minutes or ten kills. Practice uses Recruit. Neither run changes career totals or Continue. Return to the menu to recover the previous setup.

Quick Play still goes straight to Sector 7. Deploy still uses the selected arena and rules. Practice Options can hide timing or start an unguided run from the south courtyard. Check the latest crate time there. See the [session design](DESIGN.md#sector-7-first-deployment).

**First playtest.** Give five newcomers fresh profiles. Observe who repeats the route under fire and who chooses a second round without prompting. Then remove guidance and change the spawn. Expand practice only if at least four reach the elevated crate within 60 seconds and can name another approach.

#### Local setup and presentation

- Customize has three editable local kits with live binding previews. Settings adds rebinding, aim and scope tuning, toggle options, last firearm, optional firearm cycling, reticle and text choices, dark flash and three mixer previews.
- The experimental Foundry test compares floor and bridge frame intervals with bath shadows on and off. Players can accept a recommendation. Check the independent bodycam effects, glove and sight details and new pickup silhouettes in rendered play.

#### Round presets

Classic keeps 10 minutes and 25 FFA or 35 team kills. Short uses four minutes and 10 or 15 kills. Choose 0–5 competitive bots where teams permit. Short survival ends at the first Enforcer. Check that sampler results stay separate from full survival after a rematch.

#### Follow-up proposals

1. **Refine the lesson.** Expand to other maps only after the Sector 7 route passes its playtest. On Foundry 09, compare exposure with and without smoke. In Bio-Vault, follow a captioned pump or transformer cue, flash the iris and clear it with the M870. On Deadlock Bridge, mark a truck and race a previous deck time via the lower armor route.
2. Use the [realism follow-up](#realism-follow-up-for-v091) to compare cold and repeat deployments, first fire and weapon switches. Measure the first explosion separately.

**Gates.** At least four of five newcomers should find Practice unaided, switch firearms and restore a saved setup. Repeat on a physical controller at 720p. Target repeat solo deployment under three seconds. On a physical M2 Mac and an integrated Radeon, aim for 60 FPS with 95% of frame intervals under 20 ms across ten minutes including smoke and an eight-bot wave.

### Medium term · Field Trials and proposed follow-ups

These playable prototypes still need player tests before they become standard modes or equipment.

#### 1. Signal Theft on Deadlock Bridge

Use **Field Trials → Signal Theft** solo or as a private host. See the [match rules](PLAYING_MULTIPLAYER.md#signal-theft).

Move a broadcast every 45 seconds from the outer midspan deck to the west service platform, east platform and road. Give ten seconds of radio, symbol and lamp warning. The host awards one point per second to the sole occupying team regardless of numbers. Kills, empty sites and contested sites score zero. First to 90 or the leader at five minutes wins. Break ties with five uninterrupted seconds at a neutral deck site, then declare a draw after 30 seconds.

Tap for a static team ping or hold for Move, Cover or Need ammo. Show landmark, floor and shape for four seconds, one per player. Assign bots to occupy or guard with normal smoke and vision rules. Show holds and contests in results and swap sides in the same lobby.

**Gate.** Mirror 2v2 and 4v4 starts. In six of eight rounds both teams should score at two sites. Watch rotations and retakes. Move sites with a recurring spawn advantage over two seconds. Adjust warnings and access before expanding.

#### 2. Switchyard 12 and Split Power

A [private listen host](PLAYING_MULTIPLAYER.md#switchyard-12) can start a two-player duel or a balanced four-player 2v2. Completed rounds mirror the next opening. A departure during loading or play cancels the round and keeps the same ends.

The offline trial supports duels against one bot and 2v2 with three bots in a 36 × 32 m yard, with staggered entrances and sheltered ends. Give the loud mail car two exits, put a blind turn and combined power crate at Dispatch, and screen a longer flank in the service trench. Aim for first contact in 4–8 seconds in duels.

Test **Split Power** with the RPG in the mail car, Phase-40 in the trench and ammo at Dispatch. Announce both caches every 60 seconds and retain classic pickups. Mirror ten paired 2v2 openings. Each cache should draw at least three first pushes. Adjust cover before damage.

#### 3. Equipment and a support enemy

The offline **Co-op Support** trial runs ten waves on any standard arena. Try Splicer and Arc clamp separately or together. Echo and R-6 each have a separate solo Sector 7 trial with the Skirmish clock and kill limit.

- **Echo puck** replaces flash. Play three seconds of surface-specific footsteps and a reload. A blink and final click reveal it. Bots investigate once. Players can shoot it or wait.
- **R-6 carbine** replaces the AR-15. Try a modest optic, 12 rounds, 42 damage and 0.25 seconds between semi-auto shots. Even an 84-damage headshot needs a follow-up.
- **Splicer** replaces one wave-four enemy within the eight-bot cap. Telegraph armor repairs with a visible cable and sound for two seconds. Fire, cover or interruption breaks the link.
- **Arc clamp** replaces frag in co-op. Interrupt a charging machine and chain to one nearby visible ally. Bosses lose one burst and glow during brief immunity.

**Gate.** Players should explain when to trade for each item and how to counter it. Check puck deception and disclosure on headphones, speakers and captions with matching cue timing.

#### 4. Last Signal, Weekly Route and rotations

The solo Last Signal pilot covers two Bio-Vault rooms, a choice of escort and route, dropped-core recovery, two revives and a relay defense. Press leaves the same interruptible armor repair used in Co-op Support.

Weekly Route uses versioned Sector 7 codes with difficulty and seed, fixed starts, timed gates, local bests, a route recap and the Night Runner plate. Listen hosts can save [three-match rotations](PLAYING_MULTIPLAYER.md#arena-rotation) with two-choice votes.

### Long term · after playtests · proposals

1. **Last Signal.** Expand the two-room solo pilot by linking a 15–20 minute co-op operation alongside survival. Copy iris data and risk a detour for a Foundry shortcut. Disable repairs to remove a Splicer or the press to remove an armored escort. Carry the core to Deadlock and defend a truck against the Juggernaut. Report which escort was removed. The host carries stage, choices and lives. Support solo switches, a carrier sidearm, dropped-core recovery, stage revivals and retries without accounts. Scale groups before health. Test solo, duo and full squads. Four of five groups should explain the effect of their factory choice.
2. **Choose one arena after Switchyard.** If Signal Theft earns rematches, test **Floodgate 6** for 4–8 players with an exposed power bridge, sheltered armor culvert and side stairs. Later preview alternating sluices in the lobby and keep water below foot level. If Last Signal draws repeat groups, test **Listening Post** for solo or co-op with a gallery, receiver, trench and two approaches per objective. Pair radio warnings with lit sector numbers. Keep the dish sweep decorative until readable at all presets.
3. **Local challenges.** Try more routes, cosmetic decals and patches. Extend event maps to holds and the last stand. Consider bodycam replay only if players revisit recaps.

**Investment gate.** Invite the same five groups back after two weeks. Build another route if at least three try a different plan. Defer ranked queues, a full editor and mobile until returning groups ask.

## Historical teaching playbook

The milestones and checklists below preserve the original learning sequence. Use the changelog for shipped behavior.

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

## Earlier release plans (v0.1.x → v0.3.1)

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

### v0.2.0 — Internet Multiplayer (Automatic UPnP Where Available)
- [x] Automatic UPnP NAT port mapping, Public Server Browser (`GET /rooms`), and dedicated server CLI (`--dedicated-server --public`).
- [x] Automated macOS Developer ID + notarization + `.app` stapling and Windows Authenticode signing.

### v0.2.1 – v0.3.1 — Multiplayer Reliability, Combat Feel & Tactical Bodycam Overhaul *(Shipped)*
- [x] **v0.2.1:** Co-op wave bot replication & squad lives, host-authoritative combat/scoring/IDs, public-address & room host-token auth, dedicated 8p lifecycle, headshot hit-regions & pickup layers, 720p menu + 10 arena spawns.
- [x] **v0.2.2:** Crouch hitbox/stance sync, controller bindings & analog feel, smart respawn scoring, replicated smoke + 3D spatial combat audio, enemy telegraphs + FFA/perception AI + wave pacing, player-relative team markers.
- [x] **v0.2.3:** Pooled FX/lights, shotgun pellet batching, `ArenaSession` refactor, 15 Hz bounded radar, automated headless Godot regression suite + GitHub Actions CI, atomic Draft → Sign → Publish release workflow.
- [x] **v0.3.0:** Tactical bodycam 3D visual overhaul (`pbr_materials.gd`, `bodycam_post.gdshader`, shadow-casting weapon flashlight, upgraded AR-15/hands, arena dressing, scorch decals) + redesigned `biomechwar.kodade.com`.
- [x] **v0.3.1:** Complete amber-visor desktop/web/docs icon rollout (`icon.icns`, `icon.ico`, OG card) + all 19/19 `v0.2.3` audit fixes (spawn protection, host validation, spatial bot audio, cover-aware explosions/flashbangs, smoke-hidden markers, TDM scoreboard scroll, FFA ties, test profile isolation).

---

## Release plan through v0.9.3

See the [changelog](CHANGELOG.md) for the v0.4.0–v0.4.3 asset, audio and gameplay work.

| Version | Focus |
| --- | --- |
| v0.4.4 | Rebuild all four arenas, add graphics controls and measure rendering performance. |
| v0.4.5 | Improve character models and animation while keeping movement and hitboxes consistent across characters. |
| v0.4.6 | Update the HUD and menus. |
| v0.4.7 | Place sound sources in all four arenas, vary room acoustics and add movement and menu cues. |
| v0.5.0-rc.1 (draft) | Confirm lobby admission, keep groups together between matches, synchronize loading and scoring, test all map and mode combinations under packet loss, and verify desktop packaging. Test the offline Sector 7 route and Skirmish separately. |
| v0.5.0 | Ship same-lobby rematches, Sector 7 Practice, saved kits, round presets and Field Trials with a fix for delayed co-op bot death messages. |
| v0.6.0 | Add the Resistance AR-15 first-person rifle and gloves, and Bio-Vault lighting. |
| v0.7.0 | Add faction arms and first-person handling for all ten weapon slots. |
| v0.8.0 | Fit world weapons to bots and other players, and plant operator boots on ramps. |
| v0.9.0 | Add arena surfaces and impact effects, and keep combat randomness independent of effects. |
| v0.9.1 | Reduce first-equip work when assembling weapons. |
| v0.9.2 | Improve first swaps, grenade throws, rifle handling, scope transitions, smoke rendering and foot placement on slopes. |
| v0.9.3 | Lower the step of slow-walking players and bots, and correct the copyright notice. |

### Multiplayer ideas for evaluation

These proposals remain open for future releases.

- [ ] **True Server-Authoritative Movement & Client-Side Prediction:** Move authoritative character physics ticks to the host/dedicated server with client input buffering, local prediction, and smooth server-reconciliation rollback (eliminating client-trusted transforms).
- [ ] **Lag-Compensated Hitscan & Projectile Rewind:** Maintain per-tick server hitbox history snapshots (~250ms ring buffer) so the host re-simulates and validates every shot against lag-compensated target poses (zero client-trusted damage claims).
- [ ] **Competitive Dedicated Server Hardening:** Tick-rate tuning, packet-loss telemetry HUD, spectator/replay hooks, and WebRTC / relay transport exploration for strict symmetric-NAT networks.
- [ ] **Mobile / Touch-Controls Exploration:** iOS (TestFlight) and Android (`.apk`) builds.
