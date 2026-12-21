# Stage H impact effects

The same [rollout switch](light.md#activation-contract) controls world
effects and local case sounds. Legacy and study mode retain the original
impact timing, permanent mark ring, frag sphere and silent cases. The new
effects work with imported and procedural weapons.

## Timing

A hit uses the existing host-selected batch, normal and surface category.
The first entry still owns the spatial sound and the single light opportunity.
An unarmored soft hit keeps character feedback alone. Armor sends a shorter
36° spray, compared with 68° steel sparks. Concrete chips travel in a 39°
cone. Loose rubble spreads to 74° with larger chips and warmer dust.
The particles launch around the surface normal and fall under world gravity.

| From contact | Visible response |
| --- | --- |
| 0 ms | Existing hit or explosion sound. Light lasts 60 ms on stone, 90 ms on metal and 160 ms on a frag. The hot core fades over 145 ms. |
| 25 ms | Sparks or tumbling chips start. A stone-floor frag emits both. Particle lifetimes are 220 ms for sparks, 310 ms for chips and 480 ms for the primary frag burst. |
| 95–940 ms | Three soft dust cards lift, separate and settle on stone or a frag. |
| 230–1230 ms | Soot appears, holds for 350 ms and fades over 650 ms. Frame quantization applies. |

Only concrete and rubble hits leave bullet marks. Metal can represent a
moving bot. A frag samples one local downward ray on layer 1, at most 1.3 m.
Only an upward-facing static hit earns a floor mark. A dynamic obstruction
can suppress it. This is cosmetic and never feeds damage or cover tests.
The floor bias clears Bio-Vault's 12 mm finish. A plane can overhang an
edge. Flashbangs retain the separate 200 ms comfort-aware cue. No changes
to tactical smoke, collision, authority, RPCs, camera or weapon clocks.

The local 24-slot shot pool plays one synthesized Foley tick on first
contact with its existing approximate floor. Shells use a quieter, lower
pitch. The tick yields to a full voice pool. No extra character or case
physics. The effect pool starts empty and grows on demand
to 12 per kind, six shadowless lights and 48 marks. Each emitter owns one
reusable timeline, at most three dust cards and four hot core cards.
Slot reuse cancels outstanding stages. The scene owns all these nodes.

## Combat randomness

Godot 4.7.2 consumes global random values while constructing GPU and CPU
particle nodes, before a fixed seed can be set. On Metal, even creating a
particle system directly through RenderingServer advances that stream.
Both presentation modes therefore use a MultiMesh per burst with a private
random generator. Each slot reuses its instance buffer and velocity, scale
and spin arrays. The existing process materials supply the cone, speed,
gravity, drag and shrink settings. Idle slots stop processing.

The test compares a real 3° shot and the next random draw against a
no-effects control seeded with 59. Cold construction, frag-first allocation,
lazy growth, wraparound, the 10/40 ms restart boundary and mark creation
must all agree. On headless and Metal the control direction was
(−0.034044, −0.019102, −0.999238).

### Seeded release regression

The Stage F fixture seeds once before player deployment, switches from the
AR-15 to the unscoped M24 and measures actual tracer endpoints relative to
the eye. A sphere still intercepts the known bad ray. On Godot 4.7.2 Metal
the v0.5.0 checkout (595c93b) produced the following values in metres.

| Shot | Original with GPU impacts | Original without impacts and H in both runs |
| --- | --- | --- |
| First | (−3.327283, 11.98473, −159.5158) | (−3.327283, 11.98473, −159.5158) |
| Second | (3.498537, 19.19007, −158.8065) | (−0.95102, 23.60964, −158.2456) |
| Third | (3.53908, 30.30448, −157.064) | (−3.716012, 25.16157, −157.9655) |

Only the first shot precedes particle construction in the original replay.
Later seeded shots intentionally follow the no-impact sequence because the
old GPU effects consumed gameplay draws. No extra draws compensate for that
side effect. The spread formula, damage, aim and fire clocks are unchanged.
The H fixture checks within 1 mm after the first metal hit and again after
both rings wrap and a frag bursts. Run `tests/test_rendered_spread.gd` in
fresh processes with and without `--dry` for default, `--legacy-presentation`
and `--invalid-rifle`. The default invocation
requires a display and prints `PASS rendered spread`. For diagnostics use
`"$GODOT" --headless -s tests/test_rendered_spread.gd -- --headless-spread`.
Only this mode prints `PASS headless spread`. The release runner checks
each marker separately and adds display runs when `RENDERED_TESTS=1`.

`tests/test_realism_cases.gd` replays the complete case-bearing inventory
through real firing and extraction, including all eight pump pellets and
the separate R-6 trial. It compares recoil, endpoints and the next random
draw with and without effects. At 60 Hz the AR-15, MP5, 1911, M870, M24 and
R-6 ejected on frames 0, 2, 3, 25, 27 and 3 in this fixture. Legacy keeps
immediate silent cases and its procedural R-6 has no brass. The delayed
actions still discard expired cases. The shared rollout parser has no
asset dependencies so the audio autoload works before first import.

On Studio, a synthetic 300-step run refilling all 24 slots every tenth
step measured 165 µs median and 400 µs p95 for script updates and render
submissions. This excludes GPU time and full-game frame costs.

## Reproduce

Use an imported disposable copy, Godot 4.7.2 and an isolated profile.
Bound each invocation to 90 seconds. The capture requires a graphical
session and writes 15 frames and two bus recordings.

```sh
export HOME="$(mktemp -d)"
export CFFIXED_USER_HOME="$HOME" OUT="$(mktemp -d)"
test_script=tests/test_realism_impacts.gd
"$GODOT" --headless -s "$test_script"
"$GODOT" --headless -s "$test_script" -- --realism --legacy-presentation
"$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
  --fixed-fps 60 --quit-after 740 -s "$test_script" -- --capture-impacts
```

Require `PASS realism impacts` and no script errors. Headless runs exercise
three arena lifetimes. Each enhanced round submits 2,400 contacts and 12
additional frags, checks the 78 direct children at saturation, drains all
marks and verifies teardown. Seeded brass first struck at frame 39 (650 ms).

On Studio M2 Max, Metal Forward+, the Bio-Vault player camera saw the
frozen prop at −1, flash at 0, fragments at 3, dust at 8, soot at 15,
only the fading mark at 65 and a clear floor at 78. Frame 84 triggers the
actual AR-15 shot and a staged metal/rubble batch. Case contact occurred
at frame 120 in this run and can vary with launch velocity. The frag uses
the presentation entry point without applying blast damage. Repeat with
`--legacy-presentation` in a separate output directory to inspect the
shockwave, immediate sparks and silent brass.
The Foley and Impacts recordings isolate the cues with ambience stopped
and no music. The mixer runs in real time during fixed-step rendering,
so use frame counts for timing. The existing explosion reached full scale
on the isolated Impacts bus before downstream mixing. The graphical run reported the same seven texture RIDs at
exit as [Stage D](performance.md). Hardware frame budgets and multiplayer
integration remain separate checks.

## v0.9.0 integration rehearsal

The Studio rehearsal used the v0.8.0 candidate `8ad36c5` and the full
Stage F inventory. For a control, run `tests/test_carbines.gd` in a
disposable archive of that commit, then repeat with an immediate return
at the start of `ImpactPool.emit_impact`. Compare the `seeded` lines.
The 15 m hits and recoil agreed across all four cosmetics. After the hit,
the next draw changed as follows.

| Weapon | v0.8.0 with impacts | v0.8.0 control and v0.9.0 with impacts |
| --- | --- | --- |
| MP5 | 0.83704245 | 0.21321972 |
| R-6 | 0.35715985 | 0.30472335 |

The pump, projectile launch and throwable fixtures matched the previous
rehearsal on all 34 seeded or launch lines. The rendered spread test
rejected a headless invocation without the diagnostic flag.

Local evidence is in `/tmp/bmw-hrehearse.jSbx8d` on Studio. The two
`views-*` runs produced matching manifests and frame numbers for 18
routes and four smoke views per mode. The `fx-*` directories contain
the 1280×720 impact sequences and isolated Foley and Impacts recordings.
`arenas.jpg` pairs legacy and enhanced views. `proof.jpg` samples the
operator, preview, ramp and blast captures. Concurrent GPU work affected
frame times, so these captures establish no hardware performance budget.
Both modes reported the known seven texture RIDs at shutdown.
