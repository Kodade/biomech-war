# BioMech War — Game Design Document

## 1. High Concept

**BioMech War** is a dark, tactical-arcade first-person shooter set in a 2029 future-war world where human resistance fighters clash with biomechanical infiltrators across scorched night-time ruins. Built as a native desktop app in **Godot 4**, it supports solo play against Biomech AI bots and **2–8 player internet multiplayer** (Host-and-Join).

---

## 2. Core Pillars & Locked Decisions

| Area | Decision |
| :--- | :--- |
| **Title** | BioMech War |
| **Engine & Packaging** | Godot 4 (GDScript), native desktop app (Windows / macOS / Linux) |
| **Core Mode** | Arena PvP + Biomech AI Bots (Solo vs Bots, FFA, Team Deathmatch, Co-op vs Bots) |
| **Multiplayer** | Host-and-Join (2–8 players). Localhost/LAN via Godot `ENet` first; room-code relay server for zero-port-forwarding internet play in Milestone 4 |
| **Visual Style** | Stylized Dark Industrial + Free/Mixamo 3D models. Cold blue moonlight, red optics, volumetric fog, sparks, metallic PBR shaders |
| **Characters** | Cosmetic **Man / Woman** selector + **Human Resistance** or **Biomech Infiltrator** skins. Equal hitboxes, speed, and HP for fair PvP |
| **Gear Economy** | **Loadout + Map Pickups Hybrid** — spawn with primary (AR-15 or MP5) + 1911 .45 + Frag + Flashbang; contest map spawns for RPG, Bulletproof Vests, and Ammo crates |
| **Combat Feel** | Modern Tactical-Arcade: WASD + Sprint/Crouch/Jump + ADS; hitscan firearms with recoil; physical projectiles for RPG/Frag/Flashbang; 100 HP + 100 Vest Armor |
| **First Map** | **Sector 7 Ruins (2029 Future-War Night)** — scorched concrete ruins, highway overpass, sweeping searchlights, underground bunker tunnels |

---

## 3. Health, Armor & Damage Model

- **Health (HP):** `100` max. Reaching `0` kills the player/bot (respawn after 4 seconds).
- **Bulletproof Vest (Armor):** `0` on spawn, up to `100` when picked up from Vest Crates on the map.
- **Damage Absorption:**
  - **Body shots:** Vest absorbs **65%** of incoming bullet damage (reducing armor by the absorbed amount); remaining **35%** hits HP.
  - **Headshots:** `2.0x` damage multiplier and **bypasses vest armor** (rewards precision aim).
  - **Explosives (RPG / Frag):** Radial splash falloff from center to blast radius; vest absorbs **40%** of blast damage.
- **Flashbang:**
  - Detonates 1.8s after throw.
  - Line-of-sight + facing-angle check: full whiteout + audio ring for up to `3.5s` if looking at it within `16m`; brief `0.8s` partial flash if facing away.

---

## 4. Starter Arsenal

### Spawn Loadout
Players choose their primary (**AR-15** or **MP5**) before spawning, and always carry the **1911 .45**, **1× Frag Grenade**, and **1× Flashbang**.

| Weapon | Slot | Type | Damage | Fire Rate (RPM) | Mag / Reserve | Role |
| :--- | :---: | :--- | :---: | :---: | :---: | :--- |
| **AR-15** | `1` | Hitscan (Auto/Semi) | 28 | 650 | 30 / 120 | Mid-to-long range precision rifle; shines across Sector 7 ruins & overpass |
| **MP5** | `2` | Hitscan (Auto) | 20 | 850 | 30 / 150 | Fast-handling close-quarters SMG; dominates underground bunker tunnels |
| **1911 .45** | `3` | Hitscan (Semi) | 38 | 320 | 8 / 40 | Hard-hitting reliable sidearm when your primary clicks dry |
| **RPG** | `4` | Projectile (Rocket) | 125 direct / 95 splash (6m) | Single-shot | 1 / 2 | Contested power weapon on the overpass; clears rooms & armored targets |
| **Frag Grenade** | `5` / `G` | Physics Throwable | 105 splash (5.5m) | 2.5s fuse | 1 (max 2) | Bounces off walls to flush bunker corners |
| **Flashbang** | `6` / `Q` | Physics Throwable | 0 dmg (blind 3.5s) | 1.8s fuse | 1 (max 2) | Breaching tool for tunnels and contested pickups |

### Map Pickups (Respawn Timers)
- **RPG Launcher Crate** (Overpass center): respawns every `60s`.
- **Bulletproof Vest** (+100 Armor, 2 locations): respawns every `35s`.
- **Ammo Crate** (+2 mags for all held weapons + 1 Frag/Flash, 3 locations): respawns every `20s`.

---

## 5. First Map: Sector 7 Ruins (2029 Future-War Night)

A compact, symmetrical-ish 2–8 player arena (~60m × 60m) with three distinct combat zones:
1. **The Broken Overpass (High Ground):** Elevated concrete highway deck bisecting the map. Holds the **RPG spawn**, offers AR-15 sightlines over the courtyard, and is exposed to flanking fire.
2. **The Scorched Courtyard (Mid Ground):** Ruined concrete pillars, burned-out barricades, red glowing machine wreckage, and sweeping searchlights cutting through blue night fog. Holds **Bulletproof Vest** and **Ammo** spawns.
3. **Underground Bunker Tunnels (Low Ground):** Concrete storm-drain/bunker network running beneath the overpass with red emergency lighting. Tight corners tailor-made for the **MP5** and **Flashbangs**.

---

## 6. Character & Asset Pipeline

- **Player Rig:** Free rigged male & female humanoid models from **Mixamo** (`.fbx` → Godot `.glb`) with idle, run, crouch, aim, and death animations.
- **Skins:**
  - *Human Resistance:* Dark tactical jacket, matte combat vest, warm visor/headlamp.
  - *Biomech Infiltrator:* Exposed chrome/titanium skeletal accents, battle-damaged synthetic skin, faint glowing crimson eye optics.
- **Weapons:** Free CC0 low/mid-poly weapon packs (e.g., Quaternius / Kenney / Sketchfab CC0) imported as `.glb` into `assets/models/weapons/`.
- **Hitbox Invariant:** Every player uses the exact same `CapsuleShape3D` (`radius = 0.4`, `height = 1.8`) and head `SphereShape3D` regardless of Man/Woman or skin choice.

---

## 7. Multiplayer Architecture (Host-and-Join)

1. **Phase A (Localhost / LAN):** Godot's built-in `ENetMultiplayerPeer`.
   - Host runs server + local client on port `7777`.
   - Clients connect via IP (`127.0.0.1` for 2-window local testing, LAN IP for same-network play).
   - Server-authoritative hits, HP/armor, pickups, and scores; `MultiplayerSynchronizer` for smooth player transforms.
2. **Phase B (Internet Room Codes):**
   - Lightweight relay / signaling service (e.g., WebRTC + tiny Node.js/Go signaling server on Fly.io/Render, or a small UDP relay) so Host gets a 6-character room code (e.g. `S7-94K2`) and friends join from anywhere with **zero router port-forwarding**.
