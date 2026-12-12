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
| **Gear Economy** | **Loadout + Map Pickups Hybrid**: spawn with primary (AR-15 or MP5) + 1911 .45 + Frag + Flashbang; contest map spawns for RPG, Bulletproof Vests, and Ammo crates |
| **Combat Feel** | Modern Tactical-Arcade: WASD + Sprint/Crouch/Jump + ADS; hitscan firearms with recoil; physical projectiles for RPG/Frag/Flashbang; 100 HP + 100 Vest Armor |
| **First Map** | **Sector 7 Ruins (2029 Future-War Night)**: scorched concrete ruins, highway overpass, sweeping searchlights, underground bunker tunnels |
| **Brand** | "Split Helm" emblem + Chakra Petch wordmark on a Sector 7 night palette (Void / Moonlight / Optic Red). Full spec, palette and asset paths in [Section 8](#8-brand-and-visual-identity) |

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

---

## 8. Brand and Visual Identity

*Brand kit v1, added 2026-12-12. Design canvas: "BioMech War Brand Kit" (Claude Design artifact). Every asset listed here lives in `assets/brand/`.*

### 8.1 Concept: The Split Helm

The emblem is one helmeted face split down the middle by a torn seam, showing both sides of the war:

| Half | Faction | Details |
| :--- | :--- | :--- |
| **Left** | Human Resistance | Two-tone gunmetal plates, cold-blue visor slit, horizontal respirator vents, moonlight rim edge |
| **Right** | Biomech Infiltrator | Chrome plating, exposed vertical jaw ribs, circuit seams, glowing red optic |

The mark is fully geometric (no skull, no copied film iconography), so it stays ownable and works at every size. Its colors are lifted from the lighting already in `sector7_ruins.gd` and `hud.gd`, so the logo, website and in-game HUD read as one product.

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

These formalize the patterns already in `hud.gd` and `main.gd`:

- **Panels:** `panel` fill at 0.84 to 0.96 alpha, 1 to 2 px border in Moonlight at about 0.85 alpha, 6 to 10 px corner radius.
- **Alert panels** (respawn, death): fill `Color(0.14, 0.04, 0.05, 0.90)`, border Optic Red.
- **Buttons:** primary = dark teal-blue fill `Color(0.14, 0.32, 0.48)` with Frost Chakra Petch caps; destructive / exit = `Color(0.28, 0.14, 0.16)`. Minimum 44 px tall.
- **Overlays:** damage vignette `Color(0.85, 0.08, 0.08)`, flashbang whiteout `Color(0.95, 0.98, 1.0)`.
- **Iconography:** 2 px stroke line icons with square caps, matching the emblem's hard facets. No emoji in UI.
- **Imagery:** night only. Cold blue key light, red practical lights, fog, searchlight beams, silhouetted concrete ruins and the overpass. Never daylight, never green "matrix" tints.

### 8.6 Asset Inventory

All paths are relative to the repo root. SVG masters are the source of truth; every PNG, ICO and ICNS was rendered from them.

| Folder | File(s) | Size | Used for |
| :--- | :--- | :--- | :--- |
| `assets/brand/svg/` | `emblem*.svg`, `logo-*.svg`, `wordmark-*.svg`, `favicon.svg`, `app-icon-*.svg` | vector | Masters for everything below |
| `assets/brand/png/` | `logo-horizontal-{dark,light}-2000.png`, `logo-stacked-{dark,light}-1200.png`, `wordmark-*-1600.png`, `emblem-{256,512,1024}.png`, `emblem-mono-*-512.png` | various | README, press kit, video thumbnails, Godot `TextureRect` in menus |
| `assets/brand/desktop/` | `icon.svg` | vector | Godot project icon (`config/icon`) |
| | `icon.icns` (from `icon-macos-1024.png`) | 1024 | macOS export preset |
| | `icon.ico` | 16, 24, 32, 48, 64, 128, 256 | Windows export preset (micro mark at 48 and below) |
| | `icon-linux-512.png`, `icon-1024.png` | 512, 1024 | Linux `.desktop` entry, Flathub, store uploads |
| `assets/brand/web/` | `favicon.ico`, `favicon.svg`, `favicon-{16,32,48}x*.png` | 16 to 48 | Browser tabs |
| | `apple-touch-icon.png` | 180 | iOS home screen |
| | `android-chrome-{192,512}.png`, `maskable-512x512.png`, `site.webmanifest` | 192, 512 | Android / PWA install |
| `assets/brand/social/` | `og-image-1200x630.png` | 1200 x 630 | `og:image` / `twitter:image` link previews |
| | `github-social-1280x640.png` | 1280 x 640 | GitHub repo Settings, Social preview |
| | `x-header-1500x500.png` | 1500 x 500 | X (@ContractorKeith or a game account) header |
| | `youtube-banner-2560x1440.png` | 2560 x 1440 | YouTube channel art (logo sits inside the 1546 x 423 safe area) |
| | `itch-cover-630x500.png` | 630 x 500 | itch.io page cover |
| `assets/fonts/` | Chakra Petch 600/700, Inter 400/600, JetBrains Mono 500/700 (`.woff2`) + OFL licenses | | Godot theme and website |
| `assets/brand/source/` | `build_logo.py`, `build_assets.py` | | Regenerates every file above (see 8.8) |

Folders Godot does not need at runtime (`png/`, `svg/`, `web/`, `social/`, `source/`) carry a `.gdignore` so the editor skips importing them and they stay out of exported builds.

### 8.7 Wiring the Assets In

**Godot project icon** (`project.godot`, `[application]`):

```ini
config/icon="res://assets/brand/desktop/icon.svg"
```

**Export presets** (`export_presets.cfg`):

```ini
; [preset.0.options]  macOS
application/icon="res://assets/brand/desktop/icon.icns"
; [preset.1.options]  Windows Desktop
application/icon="res://assets/brand/desktop/icon.ico"
```

Windows icon embedding needs `rcedit` set under Editor Settings, Export, Windows. Without it the `.exe` keeps the default Godot icon even though the preset is set.

**Docs site** (`mkdocs.yml`, MkDocs Material). Copy `assets/brand/svg/emblem.svg` and `assets/brand/web/favicon.svg` into `docs/assets/`, then:

```yaml
theme:
  name: material
  logo: assets/emblem.svg
  favicon: assets/favicon.svg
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
<link rel="icon" href="/favicon.ico" sizes="48x48">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="manifest" href="/site.webmanifest">
<meta name="theme-color" content="#0A0F1A">
<meta property="og:title" content="BioMech War">
<meta property="og:description" content="2–8 player arena FPS set in the Sector 7 Ruins, 2029. Solo vs bots, LAN and room-code multiplayer.">
<meta property="og:image" content="https://biomechwar.kodade.com/og-image-1200x630.png">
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
