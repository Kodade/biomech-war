# Reading the HUD

The HUD is styled as a tactical bodycam feed. Most readouts are small and sit near the screen edges. If text is hard to read, turn on **Larger HUD & prompts** in [Audio & Comfort](settings.md#audio-and-comfort).

## Always on screen

| Readout | What it tells you |
| --- | --- |
| **HP** bar | Health, 0–100. You are eliminated at 0. |
| **ARMOR** bar | Vest armor, 0–100. Empty at spawn. A vest crate fills it. |
| Ammo, for example `24 / 96` | Rounds in the magazine / rounds in reserve |
| **RELOADING...** | A reload is in progress. A thin bar shows its progress. |
| **HEAT: 45%** / **OVERHEATED** | Phase-40 heat instead of ammo. At 100% it locks for about two seconds. |
| Weapon name | The weapon in your hands |
| Reticle | Your aim point. Change its color and weight in Audio & Comfort. |
| Radar | Nearby pickups and operators within about 45 m, seen from above |
| **[L] LIGHT: ON / OFF** | Weapon flashlight state and its key |
| **REC ● time** | Bodycam decoration showing your system clock |

### Radar symbols

- **Cyan plus-square:** vest crate.
- **Amber square:** ammo or power crate.
- **Blue circle with ring:** teammate.
- **Red diamond:** enemy. Enemies inside smoke you are looking through are hidden.
- Bosses use a larger marker.

## Mode readouts (top of screen)

- **Free-for-All:** match clock · **KILLS x / limit** · bot difficulty (green Recruit, cyan Veteran, red Terminator).
- **Team Deathmatch:** **RESISTANCE** score · clock · **BIOMECH** score, with **FIRST TO 35** (or 15 in Short) beneath.
- **Co-op Survival:** **WAVE x / 10** · **HOSTILES: n** · **SQUAD LIVES: n**. Between waves the hostile count becomes **NEXT WAVE IN n s**, and **INCOMING WAVE n** previews the next wave. A banner names each wave as it starts.
- **Signal Theft:** the live site marker and team scores. See [Signal Theft](../PLAYING_MULTIPLAYER.md#signal-theft).
- **Practice and Field Trials:** a banner with the current step or objective.

## Combat feedback

| Signal | Meaning |
| --- | --- |
| **✕** hitmarker at the reticle | Your shot hit. Headshots and armor breaks have their own sound and look. |
| Arcs around the reticle | Direction of incoming damage. They fade in under a second. |
| Kill feed, for example `RAVEN [AR-15] OPERATOR [HEADSHOT]` | Who eliminated whom, and with what |
| Toasts, for example **AMMO & TACTICALS RESUPPLIED** | A pickup or event happened |
| **SPAWN SHIELD 2.5s** | You cannot take damage for 2.5 seconds after spawning |
| **ELIMINATED BY name — RESPAWNING IN 3...** | You respawn after three seconds |
| **NO SQUAD LIVES REMAINING** | Co-op: the shared lives are gone, so this death ends the run |
| **4.0x // M24 OPTIC** | The M24 scope is up |

## Scoreboard and network status

- Hold **Tab** or **Back/View** for the **LIVE SCOREBOARD**: kills, deaths and team totals.
- Online, a small status label shows **HOST · n PLAYERS** or **CONNECTED · CLIENT**.
- **HOST DISCONNECTED — PRESS ESC TO RETURN TO MENU** means the host left or the connection dropped. Press **Esc**.
- **Show FPS in match** in [Graphics](settings.md#graphics) adds a frame-rate counter.

## End of match

The results screen shows **VICTORY**, **DEFEAT** or **MATCH TIED — DRAW**, the winner and the final scores. Co-op shows **RESISTANCE SURVIVED** or **OVERRUN ON WAVE n**.

- Offline: **PLAY AGAIN** or **MAIN MENU**.
- Online host: **RETURN TO LOBBY** keeps the group together. Guests see **WAITING FOR HOST**. **LEAVE MATCH** disconnects you.
