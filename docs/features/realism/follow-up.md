# Realism follow-up for v0.9.1

The [roadmap](../../ROADMAP.md#realism-follow-up-for-v091) retains the original acceptance criteria. The starting revision b9a1935 and the reviewed release 5c42e61 have identical game code. Measurements below use Godot 4.7.2, Metal Forward+ and disposable profiles. Fixed-step captures measure animation only.

## 01–04 · Throw handoff

In solo Bio-Vault, start Resistance with one frag. Press fire on tick 1 and release on 2 at 60 Hz. The old glove still showed the shell at 6.217 m on tick 22 and cleared it at 23. The new glove is empty on tick 1. The projectile position, stock and cooldown match the control through all 60 samples. The second-lap resupply is a separate benchmark requirement.

Host and joining player each threw an equipped and a quick frag over local ENet. Each input caused one authoritative launch and one debit. No joining player spawned a local projectile. The before and after traces matched for the launch transforms, input messages, 2.5 s fuse, 0.12 m radius, 105 maximum damage and 0.9 s cooldown. Both a single duplicated frame and a missing stocked mesh failed the regression. See [held equipment](throwables.md) for the render checks.

The 20 clearance paths passed at both 720p and 1080p. The short Stage H probes recorded 44 shots and 12 quick throws per presentation. Each quick throw debited one item and launched one projectile. Both saved replays passed, as did all 19 replay and corruption checks. The short smoke samples changed 779 of 800 central pixels in modern and 792 in legacy.

## 05–08 · First switches

Run `tools/benchmark_weapons.gd` in a fresh 1280 × 720 window at 40% scale and 2× MSAA with a 60 FPS cap. Use the same benchmark script on both revisions. Alternate modern, legacy, legacy, modern, modern, legacy. Each process fires after protection and runs four laps, reloads the scene and repeats.

The [M2 Air tables](air-results.md) include all first switches, the legacy M24 correction and the warm results. The corrected Air build stayed below 33 ms on all 240 windowed and 320 fullscreen switches. Modern median deployment increased by 197 ms.

These are **M2 Max diagnostics**. Before and After isolate the deployment change. Combined repeats the test after integrating the gameplay fixes. Later changes only affected smoke rendering, its regression test and documentation. The five-slot route does not create a smoke cloud. All times are milliseconds. Each slot shows the inclusive first frame of its deployment. The percentiles cover all 20 switches in that deployment.

Build | Process | Deployment | MP5 | 1911 | M870 | M24 | AR-15 | Fire | Load | p95 | p99
---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:
Before | Modern 1 | cold | 62.659 | 19.49 | 87.108 | 31.784 | 16.165 | 16.87 | 1374.01 | 62.659 | 87.108
Before | Modern 1 | repeat | 17.485 | 17.38 | 16.652 | 16.883 | 17.419 | 16.84 | 172.64 | 17.531 | 17.964
Before | Legacy 1 | cold | 15.867 | 16.991 | 17.422 | 14.419 | 17.84 | 15.93 | 1108.47 | 19.352 | 20.943
Before | Legacy 1 | repeat | 16.32 | 16.208 | 16.211 | 16.525 | 16.287 | 16.73 | 106.95 | 16.544 | 16.607
Before | Legacy 2 | cold | 17.042 | 16.565 | 17.067 | 17.206 | 15.684 | 12.61 | 1159.11 | 18.117 | 18.174
Before | Legacy 2 | repeat | 15.072 | 14.812 | 17.486 | 15.638 | 15.053 | 12.28 | 104.93 | 19.231 | 21.313
Before | Modern 2 | cold | 75.601 | 13.726 | 92.809 | 29.221 | 17.773 | 17.07 | 1309.93 | 75.601 | 92.809
Before | Modern 2 | repeat | 17.819 | 17.524 | 16.176 | 16.624 | 16.663 | 17.11 | 156.55 | 17.819 | 18.061
Before | Modern 3 | cold | 89.227 | 15.471 | 83.827 | 28.227 | 17.325 | 17.16 | 1426.96 | 83.827 | 89.227
Before | Modern 3 | repeat | 21.908 | 19.934 | 11.871 | 11.757 | 10.609 | 17.86 | 148.72 | 20.842 | 21.908
Before | Legacy 3 | cold | 17.079 | 17.004 | 17.214 | 17.28 | 16.582 | 17.66 | 1044.48 | 17.709 | 17.854
Before | Legacy 3 | repeat | 16.245 | 16.693 | 16.343 | 16.175 | 18.257 | 15.83 | 106.89 | 18.869 | 19.143
After | Modern 1 | cold | 17.215 | 16.669 | 17.558 | 17.079 | 16.63 | 16.03 | 2163.05 | 17.558 | 17.58
After | Modern 1 | repeat | 16.449 | 16.59 | 16.305 | 16.475 | 16.32 | 16.81 | 212.06 | 16.621 | 16.79
After | Legacy 1 | cold | 17.048 | 17.077 | 16.957 | 17.132 | 16.76 | 16.89 | 1068.74 | 18.911 | 19.95
After | Legacy 1 | repeat | 17.462 | 17.731 | 18.791 | 17.057 | 17.103 | 16.9 | 106.73 | 17.841 | 18.791
After | Legacy 2 | cold | 16.947 | 16.279 | 16.785 | 16.955 | 16.858 | 17.13 | 1092.7 | 17.888 | 18.144
After | Legacy 2 | repeat | 15.95 | 16.068 | 16.505 | 16.158 | 18.464 | 16.41 | 103.22 | 16.745 | 18.464
After | Modern 2 | cold | 17.781 | 17.282 | 17.644 | 16.998 | 16.867 | 16.84 | 1637.99 | 18.172 | 18.193
After | Modern 2 | repeat | 17.418 | 16.998 | 17.406 | 16.813 | 16.795 | 16.72 | 157.16 | 17.896 | 17.942
After | Modern 3 | cold | 17.599 | 17.146 | 17.198 | 17.115 | 17.037 | 16.93 | 1700.87 | 17.618 | 17.944
After | Modern 3 | repeat | 17.547 | 17.979 | 17.453 | 17.06 | 16.337 | 17.16 | 160.8 | 17.979 | 18.081
After | Legacy 3 | cold | 16.719 | 17.123 | 17.084 | 16.864 | 17.662 | 16.4 | 1074.52 | 18.071 | 18.077
After | Legacy 3 | repeat | 16.273 | 16.606 | 15.886 | 16.132 | 16.235 | 16.5 | 104.21 | 16.71 | 18.554
Combined | Modern 1 | cold | 17.286 | 16.277 | 17.216 | 17.029 | 17.48 | 17.04 | 1571.29 | 17.754 | 17.788
Combined | Modern 1 | repeat | 17.44 | 17.296 | 17.764 | 16.591 | 17.128 | 17.09 | 159.32 | 17.764 | 18.189
Combined | Legacy 1 | cold | 17.692 | 17.036 | 17.33 | 16.505 | 17.577 | 17.15 | 1092.8 | 17.692 | 17.885
Combined | Legacy 1 | repeat | 16.077 | 16.493 | 16.153 | 17.364 | 16.327 | 16.09 | 106.27 | 16.827 | 17.364
Combined | Legacy 2 | cold | 17.148 | 17.532 | 16.524 | 16.975 | 18.146 | 16.01 | 1035.54 | 18.146 | 18.28
Combined | Legacy 2 | repeat | 17.496 | 15.609 | 17.587 | 16.653 | 17.43 | 17.28 | 107.77 | 17.803 | 18.068
Combined | Modern 2 | cold | 17.793 | 17.055 | 17.386 | 16.71 | 16.72 | 17.23 | 1548.53 | 17.793 | 17.938
Combined | Modern 2 | repeat | 15.807 | 16.156 | 16.492 | 16.461 | 16.36 | 15.98 | 154.82 | 16.649 | 18.19
Combined | Modern 3 | cold | 16.28 | 20.711 | 16.933 | 17.147 | 17.204 | 15.35 | 1548.99 | 17.928 | 20.711
Combined | Modern 3 | repeat | 16.49 | 16.752 | 16.506 | 15.22 | 16.651 | 16.65 | 168.09 | 17.185 | 17.354
Combined | Legacy 3 | cold | 16.284 | 16.973 | 17.64 | 16.783 | 17.602 | 16.92 | 1049.0 | 18.019 | 18.195
Combined | Legacy 3 | repeat | 17.655 | 15.111 | 15.858 | 16.356 | 15.398 | 19.7 | 107.27 | 16.695 | 17.655

In the first modern M870 sample, 10.400 ms ran in equip, 72.798 ms elapsed before pre-draw, 2.379 ms between draw signals and 1.531 ms before the next process frame. Preparing the base shotgun alone still took 82.509 ms on first switch. Adding just the red shell finish gave 82.836 ms. Preparing the fitted assembly gave 17.624 ms. These intervals cannot identify an individual driver operation.

In the isolated trial, across the three modern processes median scene load rose from 1,374 to 1,701 ms and median time to unprotected play from 3,778 to 4,103 ms. The first candidate process also took 1,905 ms to enter the benchmark before loading. Peak RSS ranged from 611–621 MiB before and 607–610 MiB after. Repeat deployment, first fire and the seeded spread checks showed no new stall or change in shot sequence. The standard M2 Air and fullscreen targets require separate [on-device runs](perf-qa.md).

All 240 switches on the combined build took less than 33 ms. The slowest was 20.711 ms for the first pistol switch in modern process 3. Modern cold loads took 1,549–1,571 ms and first shots took 15.35–17.23 ms. The largest first-shot sample was 19.70 ms on the third legacy redeployment. The display was reserved for each process, but background load was uncontrolled.

The separate windowed Stage H probe cycles all ten slots. Each value below is the inclusive first switch in milliseconds. Only the first Resistance row in each presentation starts a new process.

The initial probes precede the close smoke and exit adjustments. The first modern run after those changes reported zero resident memory at shutdown. Its saved replay passed, but the runner failed, so its timings are listed separately and excluded. A fresh process passed with all guards enabled.

Run | Deployment | 2 | 3 | 7 | 8 | 4 | 9 | 5 | 6 | 10 | 1
---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:
Initial modern | Human Resistance cold | 17.65 | 24.198 | 16.945 | 16.709 | 17.71 | 16.839 | 16.47 | 15.27 | 16.769 | 14.74
Initial modern | Human Resistance restart | 15.312 | 15.152 | 16.831 | 16.306 | 14.698 | 16.205 | 19.779 | 16.403 | 16.993 | 19.463
Initial modern | Biomech Infiltrator cold | 16.068 | 14.069 | 13.78 | 15.575 | 16.539 | 15.41 | 15.731 | 15.289 | 16.637 | 16.206
Initial modern | Biomech Infiltrator restart | 16.062 | 17.198 | 16.607 | 16.66 | 16.355 | 15.725 | 17.087 | 16.502 | 16.624 | 16.383
Initial legacy | Human Resistance cold | 24.524 | 17.092 | 16.846 | 17.565 | 16.813 | 20.487 | 16.988 | 17.16 | 15.232 | 13.573
Initial legacy | Human Resistance restart | 17.389 | 17.488 | 17.096 | 17.667 | 13.857 | 17.627 | 12.908 | 16.189 | 19.225 | 17.882
Initial legacy | Biomech Infiltrator cold | 16.872 | 17.616 | 17.629 | 17.755 | 17.571 | 17.055 | 17.94 | 13.557 | 16.927 | 17.276
Initial legacy | Biomech Infiltrator restart | 16.985 | 17.515 | 17.764 | 18.828 | 17.041 | 17.057 | 16.937 | 16.986 | 16.766 | 16.941
Excluded modern | Human Resistance cold | 16.912 | 17.105 | 17.252 | 17.481 | 14.836 | 16.978 | 15.569 | 15.37 | 16.825 | 16.432
Excluded modern | Human Resistance restart | 16.546 | 16.152 | 15.529 | 14.452 | 16.327 | 14.856 | 16.661 | 9.281 | 16.363 | 14.469
Excluded modern | Biomech Infiltrator cold | 15.884 | 16.384 | 14.128 | 13.997 | 16.892 | 17.186 | 15.986 | 15.405 | 17.544 | 10.355
Excluded modern | Biomech Infiltrator restart | 14.486 | 16.165 | 16.227 | 17.222 | 19.743 | 14.672 | 12.625 | 12.782 | 15.112 | 16.343
0a6897d modern | Human Resistance cold | 16.35 | 24.654 | 17.874 | 17.037 | 24.721 | 14.835 | 17.332 | 12.691 | 16.206 | 17.809
0a6897d modern | Human Resistance restart | 15.784 | 18.216 | 17.267 | 17.012 | 16.915 | 16.606 | 16.237 | 16.199 | 17.077 | 17.124
0a6897d modern | Biomech Infiltrator cold | 17.557 | 24.988 | 17.261 | 15.342 | 16.004 | 17.215 | 14.945 | 15.989 | 16.903 | 16.72
0a6897d modern | Biomech Infiltrator restart | 16.705 | 17.545 | 16.217 | 16.702 | 19.153 | 15.916 | 16.489 | 16.301 | 15.533 | 16.028
0a6897d legacy | Human Resistance cold | 15.212 | 16.233 | 15.485 | 18.863 | 15.514 | 16.836 | 15.886 | 16.885 | 17.184 | 15.826
0a6897d legacy | Human Resistance restart | 15.153 | 16.609 | 17.46 | 13.12 | 15.16 | 16.193 | 17.186 | 14.798 | 17.098 | 17.34
0a6897d legacy | Biomech Infiltrator cold | 15.309 | 16.296 | 17.19 | 16.034 | 16.292 | 17.061 | 15.393 | 16.546 | 17.241 | 14.987
0a6897d legacy | Biomech Infiltrator restart | 17.278 | 17.501 | 17.397 | 17.949 | 17.675 | 13.19 | 16.843 | 18.13 | 19.408 | 12.886

The largest first switches in the Studio probes on 0a6897d were 24.988 ms modern and 19.408 ms legacy. On lap three of the first legacy deployment, a repeat switch to slot 10 took 38.084 ms, of which 0.922 ms ran in equip. This repeat exceeds 33 ms and is separate from the first-use target. The two-second bot samples only validate instrumentation.

## 09–11 · M24

Use `tools/realism/optics/capture.gd` with a fresh `OUT`, 1280 × 720, `--fixed-fps 60` and `-- --review`. Inspect ticks 411–425 of the 600-tick route. The second rim and displaced glow at 419 cleared while all 600 position, slot, ammunition, reload and FOV samples matched. The HUD owns the aiming point from the first scoped tick. The 22° target and instantaneous scoped accuracy remain unchanged.

For the full transition matrix use `-- --matrix --hz=60`. Repeat at 30, 60 and 120 Hz with matching fixed FPS at 1280 × 720 and 1920 × 1080. Run each again with `--infiltrator`. Include reversal, short taps, a shot, interruption and swap. Inspect the saved PNGs alongside the pixel error for every scoped frame. All 12 combinations passed across 1,848 frames. A separate pixel scan found all four crosshair bars in each of the 924 unscoped frames. Their axes met within 0.71 output pixels of center. The 924 scoped samples had a maximum crosshair offset of 0.7072 output pixels (rounded up). One 1080p 120 Hz capture timed out at frame 247. Its full replacement used a longer wall timeout with the same frame rate and resolution.

## 12–14 · AR-15

On both rigs fire on tick 6, release on 9 and reload on 38 of 170 ticks at 60 Hz. Before reload the three local index joints went from no motion to 0.70°, 2.00° and 4.00°. The pistol fingertip remained at 4.01°. The AR charging handle stayed still on fire. The motion and runtime tests cover the last round, dry input, bursts, cancellation and interruption. Rebuild the cloth mesh with `tools/realism/rifle/folds.gd` after importing the arms.

On the 600-tick walk, ticks 30–82 covered 5.373 m with 5.29 px of vertical wrist travel at 720p. Both rigs retained the 114-tick reload (1.90 s). The wrist was below frame for five ticks, the magazine center for six. Locked wrist drift stayed under 0.005 mm. The separate [15-second route](route.md) uses different movement and timing. At the default 78° FOV, travel there was 5.30 px. At 60° and 110° it was 7.44 and 3.01 px respectively. The tighter view put the magazine center below frame for 14 ticks.

## 15–17 · Smoke

Run `tools/realism/smoke/capture.gd` with a fresh `OUT` at 1280 × 720 and real frame timing. The diagnostic waits for eight wave 7 enemies and renewed smoke five metres ahead, then freezes the scene and expiry clock for isolation. Compare the full view with puff 7 alone and removed. The old entry face vanished as it crossed the near plane. The shader now measures the ray segment inside the puff up to opaque geometry. An expanded raster mesh keeps the exit face visible through the fade without extending the analytic smoke radius.

In `tools/realism/smoke/test_cover.gd` the original isolated puff exposed the full black/white target at entry. The new transmitted contrast held at 0.322 from 20 cm outside to 20 cm inside. Full-cloud contrast measured 0.001 and 0.004 from opposite sides and 0.008 inside. Bot sight and HUD suppression recovered on deactivation. One and five loads in the same viewport each reported seven texture handles at shutdown in both presentations. That warning remains unexplained.

The first revision made a nearby black and white target easier to see at five of 72 camera and range combinations. The updated shader starts attenuating nearer the eye and reaches full opacity over a shorter visible segment. With haze disabled, move the camera to z = 0, ±2, ±4, ±5, 5.5 and 6 m. Face toward the origin (negative z at zero) with the panel face 30, 45, 60, 75, 90, 110, 150 and 200 cm ahead. Relative to the original build, 65 samples showed lower contrast and seven matched. The five regressions are permanent test cases. The test also walks out of puff 7 in 2 cm steps. Before the exit fix, contrast jumped from 0.322 to 1.000 in one step. With the update, the largest step was 0.049. Inspect frames 102–109 of the full walk for the last layer clearing.

At 40% scale and 2× MSAA the two clouds added 24 visible draws. A 64 × 36 ray grid estimated 6.26 puff layers on average and 17 at peak, excluding particles and opaque occlusion. The Metal HUD reported whole-scene GPU medians of 10.80 → 5.10 ms with smoke, 11.14 → 5.07 ms on repeat and 4.295 → 4.72 ms with smoke hidden. Without haze, 22 draws remained and times were 8.37 → 4.96 ms. The initial 4.36 ms shader trial was superseded after the close-range checks. The final legacy control with the same shader measured 5.01 and 5.17 ms with both clouds and 4.67 ms with smoke hidden. These are paused M2 Max diagnostic samples. Godot returned zero for viewport GPU time, so the figures use the fourth Metal HUD batch per view. The background load was uncontrolled.

The [M2 Air baseline](air-results.md#ten-minute-smoke-trials) averaged 25.535 FPS over ten minutes. The comparison remains open. Follow the [performance procedure](perf-qa.md) for unchanged and updated code in both presentations. Start each run on AC, locally signed in, with the built-in display active and no competing work or user input. Preserve each discarded run. For the long comparison record each minute of the 600 measured seconds, active enemy counts, smoke coverage, frame times, memory and thermal conditions. Compare matched workloads even if they miss the separate 60 FPS goal.

## 18–21 · Integration and playtests

- **18** — All 13 rollback checks passed, including conflicting flags, saved settings, invalid and missing assets and recovery. All three [fullscreen M2 Air trials](air-results.md#five-bot-warm-trials) passed with five bots. Modern measured 59.984, 59.985 and 59.189 FPS with p95 of 19.142, 19.173 and 19.635 ms. Two trials in the first legacy set missed. The full legacy retry passed after cooldown.
- **19** — The eye-height checks covered both directions on Bio-Vault, Sector 7, Foundry 09, Deadlock Bridge and Switchyard. All ten sampled lanes kept a clear line to the moving target and showed a new impact. The 48 combinations of white or pink, regular or bold, four render scales and three shake levels retained the sight. Peak vertical camera travel from neutral fell from 1.113 mm to 0.57 mm to zero. A connected peer walked, crouched, turned and returned with the pistol on level ground and both slope directions at 2, 13 and 20 m. Silent aim has no replicated signal. A tracer triggered a temporary raise. The new ground sample fixed a 38 mm sole-center gap at 20 m. A shorter trailing stride kept the shin guard clear during the uphill crouch. Knee lift remained pronounced uphill. At 20 m on the ramps the boots moved a median 2.9–5.2 mm per tick across consecutive near-ground samples. Furnace backlighting and bright reflections on the wet bridge made distant movement harder to distinguish. Four cosmetics matched for hit regions, health, movement and reach. Arena collision manifests matched the control. See [world motion](world.md).
- **20** — The HUD and clean 15-second walks matched across 900 gameplay ticks. Each screening clip has 450 frames with identical stereo audio. No viewer responses yet. Show five new viewers the clean pair once each at 1×, alternating AB and BA. Hide controls and stop for discomfort. Lock verbatim reload descriptions, preferred weight and any tracking issues before revealing the key or HUD. Four of the same five must both explain the reload unaided and prefer the new weight. Record retests separately.
- **21** — All 12 automated network cases passed with delay and loss, plus a local three-player rematch. Still needed are physical mouse and controller tracking and misses, matching signed Windows gameplay and the [cross-household sequence](../../PLAYING_MULTIPLAYER.md#cross-household-feedback). Compare scores, winners and lobby returns after TDM, a map change for FFA and one more match without rejoining. Record platforms, builds and disconnects privately.
