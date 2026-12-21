# BioMech War: Game Design Document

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
| **Gear Economy** | **Loadout + Map Pickups Hybrid**: carry four primaries, a 1911 .45 and three grenade types. Contest power weapons, vests and ammo |
| **Combat Feel** | Modern Tactical-Arcade: WASD + Sprint/Crouch/Jump + ADS; hitscan firearms with recoil; physical projectiles for RPG/Frag/Flashbang; 100 HP + 100 Vest Armor |
| **First Map** | **Sector 7 Ruins (2029 Future-War Night)**: scorched concrete ruins, highway overpass, sweeping searchlights, underground bunker tunnels |
| **Brand** | Weathered dark gunmetal biomechanical helmet with glowing amber 3-segment visor + Chakra Petch wordmark on a Sector 7 night palette (Void / Moonlight / Amber / Optic Red). Full spec, palette and asset paths in [Section 8](#8-brand-and-visual-identity) |

---

## 3. Health, Armor & Damage Model

- **Health (HP):** `100` max. Reaching `0` kills the player/bot (respawn after 3 seconds, then a 2.5-second spawn shield).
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
Starting Primary selects the opening gun. Every operator carries the AR-15, MP5, M870, M24, 1911 .45, frag, flash and smoke. The power crate grants the RPG-7 and Phase-40.

Three local kits store the arena, mode, preset, competitive bot count, difficulty, opening gun and team settings. Preview uses current input bindings and round limits. Clients apply only their gun. The host owns map and rules, and lobby team allocation takes precedence over a saved solo side. Controls, mixer, comfort and graphics are local profile preferences. Dark flash preserves duration and opacity. Calibration is offline only and requires explicit acceptance to change graphics.

| Weapon | Slot | Type | Damage | Fire Rate (RPM) | Mag / Reserve | Role |
| :--- | :---: | :--- | :---: | :---: | :---: | :--- |
| **AR-15** | `1` | Hitscan (Auto/Semi) | 28 | 650 | 30 / 120 | Mid-to-long range precision rifle; shines across Sector 7 ruins & overpass |
| **MP5** | `2` | Hitscan (Auto) | 20 | 850 | 30 / 150 | Fast-handling close-quarters SMG; dominates underground bunker tunnels |
| **1911 .45** | `3` | Hitscan (Semi) | 38 | 320 | 8 / 40 | Hard-hitting reliable sidearm when your primary clicks dry |
| **RPG** | `4` | Projectile (Rocket) | 125 direct / 95 splash (6m) | Single-shot | 1 / 2 | Contested power weapon on the overpass; clears rooms & armored targets |
| **Frag Grenade** | `5` / `G` | Physics Throwable | 105 splash (5.5m) | 2.5s fuse | 1 (max 2) | Bounces off walls to flush bunker corners |
| **Flashbang** | `6` / `Q` | Physics Throwable | 0 dmg (blind 3.5s) | 1.8s fuse | 1 (max 2) | Breaching tool for tunnels and contested pickups |

### Map Pickups (Respawn Timers)
- **Power Crate** (Overpass center): respawns every `60s`.
- **Bulletproof Vest** (+100 Armor, 2 locations): respawns every `35s`.
- **Ammo Crate** (+2 mags for each firearm, reserve capped at 5 mags, + 1 Frag/Flash/Smoke up to 2 each): respawns every `20s`.

---

## 5. First Map: Sector 7 Ruins (2029 Future-War Night)

A compact, symmetrical-ish 2–8 player arena (~60m × 60m) with three distinct combat zones:
1. **The Broken Overpass (High Ground):** Elevated concrete highway deck bisecting the map. Holds the **RPG spawn**, offers AR-15 sightlines over the courtyard, and is exposed to flanking fire.
2. **The Scorched Courtyard (Mid Ground):** Ruined concrete pillars, burned-out barricades, red glowing machine wreckage, and sweeping searchlights cutting through blue night fog. Holds **Bulletproof Vest** and **Ammo** spawns.
3. **Underground Bunker Tunnels (Low Ground):** Concrete storm-drain/bunker network running beneath the overpass with red emergency lighting. Tight corners tailor-made for the **MP5** and **Flashbangs**.

### Sector 7 first deployment

Practice and Skirmish are temporary offline sessions on the real arena. Practice uses normal FFA movement, weapons and pickups. Follow the distance and UP/DOWN markers to the west vest, tunnel ammo and overpass power crate. Jump at the ramp edges. One Recruit joins when you take the crate. Fire the RPG-7 from a safe distance, then switch to the Phase-40, fire a short burst and release to cool. Respawning keeps your progress. Route progress controls completion, so players can take their time below the overpass and find the ramp. The finish offers retry, main menu and a solo Skirmish using the player's chosen difficulty.

Options can hide the elapsed time and target. The experimental unguided run begins in the south courtyard and ends on collecting the power crate. It skips route markers, pickup radar, intermediate crates and the Recruit. Store only the latest unguided time locally.

Keep these sessions out of career totals and Continue. Restore the previous operator, map, mode and difficulty before populating the menu. Hide Practice during joins and live lobbies. Classic deployment and network rules stay independent. See the [roadmap](ROADMAP.md) for expansion criteria.

---

### Match presets and experimental rules

The host owns the preset, competitive bot count and mode. Keep the six-argument roster RPC. Only the host adds round settings to the outgoing roster. Guest profiles advertise protocol support and cannot supply match settings. Classic accepts older development peers with bots off or all five enabled. Block unsupported starts before loading.

Keep short-round statistics and highest wave separate from Classic. Field Trials never update either record set or Continue. Switchyard uses the selected competitive clock and score limit with one or three bots offline. [Private Switchyard](PLAYING_MULTIPLAYER.md#switchyard-12) requires two humans for FFA or two per team for TDM. The host sends the pickup layout and starting end through the roster extension. Only compatible peers can start. Keep team membership and reverse the ends after completed rounds. Support trials use full survival so the wave-four Splicer is reachable. [Signal Theft](PLAYING_MULTIPLAYER.md#signal-theft) uses a separate host clock and objective score. Publish hold and contest times before the result, then swap sides when reopening the lobby.

The host locks arena changes during a three-match rotation. Guests advertise voting support in their profiles and the host advertises it in the optional round settings. Send ballots and tallies only to compatible guests. On return to the lobby, advance once using votes from connected players. Signal Theft and Switchyard stop rotations.

Echo and R-6 use Skirmish rules. Weekly Route uses fixed solo spawns, seeded gate order and a physics clock that starts on movement. Compare only matching versioned codes. Last Signal shares the Splicer’s two-second, interruptible armor repair with Support. A dropped core stays recoverable on the carrier’s route.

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

---

## 8. Brand and Visual Identity

*Brand kit v2, updated 2026-12-13 for the v0.3.0+ tactical bodycam redesign (superseding the v1 Split Helm vector kit from 2026-12-12). Every asset listed here lives in `assets/brand/`.*

### 8.1 Concept: The Amber-Visor Tactical Helm

The primary emblem is a weathered, battle-scarred dark gunmetal biomechanical helmet set against an obsidian night backdrop, anchored by a glowing three-segment amber-orange tactical visor slit (`muzzle_amber`). It replaces the v1 blue/red "Split Helm" geometric mark to match the gritty v0.3.0 bodycam aesthetic across desktop icons, web favicons, social banners, and documentation:

| Element | Visual Treatment |
| :--- | :--- |
| **Shell & Plating** | Battle-worn dark gunmetal armor plates with scorched rust patina, heavy matte specular highlights, and exposed neck cabling |
| **Visor Slit** | Three-segment glowing amber-orange optic slit (`#FFC759` / warm tactical amber) — high-contrast focal point that stays legible down to 16 px favicons |
| **Backdrop** | Deep obsidian/void dark ground so app icons, browser tabs, and social banners read consistently across macOS, Windows, Linux, and web |

Legacy v1 Split Helm vector lockups remain in `assets/brand/svg/` and `assets/brand/png/` for archival reference, while all active desktop, web, docs, and social surfaces use the v2 amber-visor helmet assets.

### 8.2 Logo Lockups

| Lockup | Use | Master file |
| :--- | :--- | :--- |
| **Stacked** (emblem over BIOMECH / WAR + "SECTOR 7 · 2029") | Main menu title, splash screen, posters, README hero | `svg/logo-stacked-dark.svg`, `svg/logo-stacked-light.svg` |
| **Horizontal** (emblem + BIOMECH WAR on one line) | Website header, docs header, launcher, banners | `svg/logo-horizontal-dark.svg`, `-light.svg`, `-mono.svg` |
| **Wordmark only** | Tight horizontal spaces, credits, footers | `svg/wordmark-dark.svg`, `svg/wordmark-light.svg` |
| **Emblem only** | App icons, avatars, loading spinner, watermark | `svg/emblem.svg`, `svg/emblem-mono-light.svg`, `svg/emblem-mono-dark.svg` |
| **Micro mark** (favicon weight) | Anything 48 px or smaller | `svg/favicon.svg` |

**Wordmark:** "BIOMECH" in Frost `#E6F2FF` (or Void `#05080D` on light backgrounds) + "WAR" in Optic Red `#FF2A1F`. Set in Chakra Petch Bold, outlined to paths in every SVG so no font install is needed to display it.

**Rules**

- **Clear space:** keep at least the width of the optic socket clear on every side of any lockup.
- **Minimum size:** emblem 24 px tall; horizontal lockup 140 px wide. Below 48 px, always switch to the micro mark.
- **Backgrounds:** prefer Void, Night or Panel. On light backgrounds use the `-light` files. On photos or busy scenes use the one-color `mono` versions.
- **Do not:** recolor the optic anything other than red, swap the faction halves, add drop shadows or bevels, stretch, rotate, or set "BIOMECH WAR" in another font.

### 8.3 Color Palette

All values were sampled from the game's own scripts, then named. Godot `Color()` values are ready to paste into GDScript.

#### Night (backgrounds, about 70% of any screen)

| Token | Hex | Godot | Use |
| :--- | :--- | :--- | :--- |
| `void` | `#05080D` | `Color(0.02, 0.03, 0.05)` | Deepest background, ruins silhouettes, seams |
| `night` | `#0A0F1A` | `Color(0.04, 0.06, 0.10)` | Main menu background, website body |
| `panel` | `#0D1424` | `Color(0.05, 0.08, 0.14)` | HUD panels, cards, scoreboard (use at 0.84 to 0.96 alpha in-game) |
| `fog` | `#121C30` | `Color(0.07, 0.11, 0.19)` | Volumetric fog tint, gradients |
| `horizon` | `#24385F` | `Color(0.14, 0.22, 0.38)` | Hairline borders, dividers, sky glow |

#### Steel (surfaces and the emblem)

| Token | Hex | Godot | Use |
| :--- | :--- | :--- | :--- |
| `gunmetal_dark` | `#1C222C` | `Color(0.11, 0.13, 0.17)` | Human-side shadow plates |
| `gunmetal` | `#2E3540` | `Color(0.18, 0.21, 0.25)` | Human-side plates, neutral buttons |
| `steel_mid` | `#4A5463` | `Color(0.29, 0.33, 0.39)` | Disabled states, plate edges |
| `chrome` | `#9EA8B8` | `Color(0.62, 0.66, 0.72)` | Biomech plating, secondary text on dark |
| `chrome_light` | `#D9E0EB` | `Color(0.85, 0.88, 0.92)` | Highlights, body text on dark |

#### Signal (light, accents and status, about 30% combined)

| Token | Hex | Godot | Use |
| :--- | :--- | :--- | :--- |
| `moonlight` | `#8CB8FF` | `Color(0.55, 0.72, 1.00)` | Rim light, section labels, links, Human-side accent |
| `hud_cyan` | `#8CD9FF` | `Color(0.55, 0.85, 1.00)` | Ammo counter, kill count, visor glow |
| `frost` | `#E6F2FF` | `Color(0.90, 0.95, 1.00)` | Primary text, wordmark |
| `optic_red` | `#FF2A1F` | `Color(1.00, 0.16, 0.12)` | **Brand accent.** "WAR", Biomech optic, danger, enemy markers. Keep it under about 10% of a screen |
| `optic_deep` | `#8C0A06` | `Color(0.55, 0.04, 0.02)` | Pressed red buttons, emergency lights, damage vignette |
| `muzzle_amber` | `#FFC759` | `Color(1.00, 0.78, 0.35)` | Pickups, toasts, muzzle flash, warnings |
| `status_ok` | `#73F299` | `Color(0.45, 0.95, 0.60)` | Room code, connected, "fair PvP" note |
| `status_error` | `#FF6659` | `Color(1.00, 0.40, 0.35)` | Connection errors, inline warnings |

**Contrast:** Frost, Chrome Light, Chrome and every Signal color pass WCAG AA (4.5:1) as text on Void, Night and Panel. Optic Red is the tightest at 4.9:1 on Panel, so keep red text at 14 px or larger. On Gunmetal (`#2E3540`) buttons, Optic Red (3.3:1) and Status Error (4.3:1) fail: use Frost or Chrome Light there. Mid Steel and Horizon are for lines and fills only, never text.

**Faction coding:** Human Resistance = Moonlight blue. Biomech Infiltrator = Optic Red. Use the same pairing on team scoreboards, kill feed name colors and Team Deathmatch UI.

### 8.4 Typography

All three families are free Google Fonts under the SIL Open Font License, so they can ship inside the Godot export and on the website. Godot 4 loads `.woff2` directly; copies are in `assets/fonts/`.

| Role | Family | Weights | Where |
| :--- | :--- | :--- | :--- |
| **Display / HUD** | Chakra Petch | 600, 700 | Logo, headings, menu buttons, HUD labels, weapon names |
| **Body / Docs** | Inter | 400, 500, 600 | Website and docs copy, settings, tooltips |
| **Data / Codes** | JetBrains Mono | 500, 700 | Room codes (`S7-94K2`), ammo `30 / 120`, timers, scoreboard numbers, CLI snippets |

**Scale (1280 x 720 base viewport):** H1 56/700 · H2 32/700 · HUD label 14/600 uppercase, 0.12 to 0.18em tracking · Body 16/400 at 1.5 line height · Caption 12 to 13. Fixed-width digits for any number that counts up or down, so it does not jitter.

### 8.5 UI and HUD Styling

The menu and HUD use a 1280 × 720 design canvas independent of 3D render scale.

- **Deployment** uses stills from our four arenas behind the rotating operator. Arena thumbnails mirror the dropdown, including host control. Quick Play always opens Sector 7. Deploy uses the selected arena.
- **In a match** the two 74 px corner panels have translucent backgrounds with cyan outer edges. Health changes from green to coral at 25 HP. The current count is larger than the reserve. The top bar keeps the active mode’s score or wave status.
- **Pause** shows the control legend for the active input device beside live graphics settings. In multiplayer the match keeps running.


- **Panels:** `panel` fill at 0.84 to 0.96 alpha, 1 to 2 px border in Moonlight at about 0.85 alpha, 6 to 10 px corner radius.
- **Alert panels** (respawn, death): fill `Color(0.14, 0.04, 0.05, 0.90)`, border Optic Red.
- **Buttons:** primary = dark teal-blue fill `Color(0.14, 0.32, 0.48)` with Frost Chakra Petch caps; destructive / exit = `Color(0.28, 0.14, 0.16)`. Minimum 44 px tall.
- **Overlays:** damage vignette `Color(0.85, 0.08, 0.08)`, flashbang whiteout `Color(0.95, 0.98, 1.0)`.
- **Iconography:** 2 px stroke line icons with square caps, matching the emblem's hard facets. No emoji in UI.
- **Imagery:** night only. Cold blue key light, red practical lights, fog, searchlight beams, silhouetted concrete ruins and the overpass. Never daylight, never green "matrix" tints.

### 8.6 Asset Inventory

All paths are relative to the repo root. Desktop, web, and social raster assets are derived from the v2 amber-visor helmet masters (`icon-1024.png` and `og-image-1200x630.png`); legacy v1 SVG lockups remain in `assets/brand/svg/`.

| Folder | File(s) | Size | Used for |
| :--- | :--- | :--- | :--- |
| `assets/brand/desktop/` | `icon-1024.png` | 1024 x 1024 | Master desktop icon & Godot project icon (`config/icon`) |
| | `icon.icns` (built from `icon-1024.png` via `sips` + `iconutil`) | 16–1024 (`@1x`/`@2x`) | macOS export preset (`.app` / `.dmg`) |
| | `icon.ico` (built from `icon-1024.png`) | 16, 24, 32, 48, 64, 128, 256 | Windows export preset (`.exe`) |
| | `icon-linux-512.png`, `icon-macos-1024.png` | 512, 1024 | Linux `.desktop` entry, Flathub, store uploads |
| `assets/brand/web/` | `favicon.ico`, `favicon-{16,32,48}x*.png` | 16 to 48 | Browser tabs |
| | `apple-touch-icon.png` | 180 | iOS home screen, website & docs navbar emblem |
| | `android-chrome-{192,512}.png`, `maskable-512x512.png`, `site.webmanifest` | 192, 512 | Android / PWA install |
| `assets/brand/social/` | `og-image-1200x630.png` | 1200 x 630 | `og:image` / `twitter:image` link previews & `README.md` hero banner |
| | `github-social-1280x640.png` | 1280 x 640 | GitHub repo Settings, Social preview |
| | `x-header-1500x500.png` | 1500 x 500 | X (@ContractorKeith or a game account) header |
| | `youtube-banner-2560x1440.png` | 2560 x 1440 | YouTube channel art (logo sits inside the 1546 x 423 safe area) |
| | `itch-cover-630x500.png` | 630 x 500 | itch.io page cover |
| `assets/brand/svg/` | `emblem*.svg`, `logo-*.svg`, `wordmark-*.svg`, `favicon.svg`, `app-icon-*.svg` | vector | Legacy v1 Split Helm vector lockups |
| `assets/brand/png/` | `logo-horizontal-{dark,light}-2000.png`, `logo-stacked-{dark,light}-1200.png`, `wordmark-*-1600.png`, `emblem-{256,512,1024}.png`, `emblem-mono-*-512.png` | various | Legacy v1 raster lockups |
| `assets/fonts/` | Chakra Petch 600/700, Inter 400/600, JetBrains Mono 500/700 (`.woff2`) + OFL licenses | | Godot theme and website |
| `assets/brand/source/` | `build_logo.py`, `build_assets.py` | | Legacy v1 vector asset generator (see 8.8) |

Folders Godot does not need at runtime (`png/`, `svg/`, `web/`, `social/`, `source/`) carry a `.gdignore` so the editor skips importing them and they stay out of exported builds.

### 8.7 Wiring the Assets In

**Godot project icon** (`project.godot`, `[application]`):

```ini
config/icon="res://assets/brand/desktop/icon-1024.png"
```

**Export presets** (`export_presets.cfg`):

```ini
; [preset.0.options]  macOS
application/icon="res://assets/brand/desktop/icon.icns"
; [preset.1.options]  Windows Desktop
application/icon="res://assets/brand/desktop/icon.ico"
```

Windows icon embedding needs `rcedit` set under Editor Settings, Export, Windows. Without it the `.exe` keeps the default Godot icon even though the preset is set.

**Docs site** (`mkdocs.yml`, MkDocs Material). Copy `assets/brand/web/apple-touch-icon.png` to `docs/assets/emblem.png` and `assets/brand/web/favicon-48x48.png` to `docs/assets/favicon.png`, then:

```yaml
theme:
  name: material
  logo: assets/emblem.png
  favicon: assets/favicon.png
  palette:
    scheme: slate
    primary: custom
    accent: custom
extra_css:
  - assets/brand.css
```

```css
/* docs/assets/brand.css */
[data-md-color-scheme="slate"] {
  --md-default-bg-color: #0A0F1A;
  --md-primary-fg-color: #0D1424;
  --md-accent-fg-color: #FF2A1F;
  --md-typeset-a-color: #8CB8FF;
}
```

**Website `<head>`** (`biomechwar.kodade.com`, files from `assets/brand/web/` and `social/` served at the site root):

```html
<link rel="icon" href="/favicon.ico?v=030" sizes="48x48">
<link rel="icon" href="/favicon-32x32.png?v=030" type="image/png" sizes="32x32">
<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=030">
<link rel="manifest" href="/site.webmanifest">
<meta name="theme-color" content="#0A0F1A">
<meta property="og:title" content="BioMech War">
<meta property="og:description" content="2–8 player arena FPS set in the Sector 7 Ruins, 2029. Solo vs bots, LAN and room-code multiplayer.">
<meta property="og:image" content="https://biomechwar.kodade.com/og-image-1200x630.png?v=030">
<meta name="twitter:card" content="summary_large_image">
```

### 8.8 Regenerating Assets

The SVGs are built by script so the palette and geometry stay consistent. To change a color or the emblem, edit `assets/brand/source/build_logo.py`, then:

```bash
cd assets/brand/source
npm i @fontsource/chakra-petch @fontsource/inter     # fonts used to outline the wordmark
pip install fonttools pillow                          # plus rsvg-convert (librsvg) on PATH
python3 build_assets.py                               # writes ./dist/assets/brand/
```

Copy `dist/assets/brand/*` over `assets/brand/`. Bump the brand kit version and date at the top of Section 8 when anything visual changes.
