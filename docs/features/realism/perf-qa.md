# On-device performance QA for #60

Run locally from the repository root on a Mac with Python 3.9+, Git, tar,
ps and Godot 4.7.2. Set `GODOT` to the executable if it isn't on PATH as
`godot`. Use a trusted local commit. The runner archives HEAD by default,
ignoring uncommitted game changes. Use the same runner for both builds.

```sh
qa=tools/realism/performance
stage=H # Use F on full-kit builds before the four arena updates.
python3 "$qa/run.py" smoke --stage "$stage"
python3 "$qa/run.py" smoke --stage "$stage" --legacy-presentation
```

Smoke runs one swap lap per Practice deployment for D and E and four for
F and H. Both Foundry fixtures run in the same 1280 × 720 window, with
four seconds of warmup and two seconds measured
each. This checks instrumentation only. Keep the game focused and leave
the keyboard, controller and mouse alone. Smoke records and warns about
focus loss. All fullscreen trials reject it.

Choose the stage matching the archived revision. The same profile applies
to both presentations. Modern uses `--realism`. Rollback requires every
activation to be off. Replay checks the actual game arguments, kit, slot
sequence, shots, pickups and timing traces against that selection.

| Stage | Required modern presentation |
| --- | --- |
| D | Resistance AR-15 only |
| E | AR-15, 1911 and M24 on Resistance and Infiltrator |
| F | Both rigs, all ten slots, including crate RPG-7 and Phase-40, plus the R-6 field trial |
| H | F plus ArenaDetails in Sector 7, Foundry, Deadlock Bridge and Switchyard |

For the separate arena branch use `--stage D --arenas`. The probe loads
the four scenes after timing and checks that rollback removes ArenaDetails.
Run the arena branch's separate `test_realism_arenas.gd` route and sightline
checks and the [Bio-Vault reference route](route.md) alongside this probe.
Repeat on the final integrated revisions before acceptance.

## Full measurements

Use the same idle M2 Air, internal display at its normal resolution, AC
power, graphics driver and thermal starting conditions. Check background
load and cool down between commands. Run each separately. Repeat for
the comparison revision, adding `--legacy-presentation` for rollback.
Without `--acceptance` all results are diagnostics. Acceptance checks M2
Air hardware before launch and requires AC, at least 30 seconds without
physical input, an unlocked local console and an awake internal main
display before, during and after each process. Allow the idle interval
before starting the runner, for example with a delayed local command.
Inspect `conditions.jsonl` for thermal warnings, CPU limits and background
CPU percentages before and after import and each trial. Discard mismatched
conditions. Replay applies the same CPU and GPU limit checks through the
last sample. These samples cannot establish equal chip temperatures.

```sh
rev=$(git rev-parse HEAD)
python3 "$qa/run.py" events --revision "$rev" --stage H --acceptance
python3 "$qa/run.py" warm --revision "$rev" --stage H --acceptance
python3 "$qa/run.py" stress --revision "$rev" --stage H --acceptance
```

All three use real fullscreen Forward+, VSync, 60 FPS cap, 40% 3D scale,
2× MSAA, bodycam on and dummy audio. Compare reported screen, window and
root texture sizes across builds. The reported texture includes the
1280 × 720 canvas stretch. A 2940 × 1846 window on the Air can report a
6753 × 3796 root texture. Discard mismatches or interrupted runs.
Each process has its own HOME, CFFIXED_USER_HOME, temporary and XDG paths.
Import times out after 180 seconds. Graphical limits are 150 seconds for
smoke, 240 for events, 120 per warm process and 680 for stress.

- **Events** loads Sector 7 Practice through first post-draw, fires after
  spawn protection, checks ammunition loss and cycles MP5, 1911, M870,
  M24 and AR-15 four times. Reload the scene and repeat in the same process.
  F and H add the crate grant, plasma and all three throwables, then
  deploy separately with R-6. Shot rows hold slot, model, activation,
  elapsed ms and ammunition consumed or plasma heat gained. Only the first
  cold row starts a fresh process. Later cold rows mark first deployment
  of that rig or kit. OS and driver caches can persist.
  Swap rows hold zero-based lap, slot, synchronous equip ms, inclusive
  frame ms and presentation active. Shot and swap frames include the wait
  for the next process frame.
  F and H check held equipment on slots 5, 6 and 10 through its own arm
  rig and require a visible canister mesh on a camera layer at equip and
  before fire. Lap 0 consumes each throwable. Resupply once before lap 1,
  outside swap timing, and require stock at every throwable swap. Laps
  1–3 only equip the items. After the swaps, quick-throw each from the AR-15.
  Quick throws launch immediately. Check the visible glove and reject any
  remaining shell mesh during the gesture. Each quick row records slot,
  ammunition used, launch count, overlay activation, empty glove and rifle
  activation after recovery. Require one debit and one launch in both modes.
  Modern requires all three flags on. Rollback requires all off. Both retain the rifle slot
  and restore its viewmodel. These 12 quick throws are separate from the
  44 first shots and throws across both factions.
- **Warm** runs three fresh processes, each with 15 seconds of warmup and
  60 seconds measured in Foundry 09 FFA with five active bots. Keep natural
  RPG pickups. Inspect the slot histogram and transitions before comparing
  results. Each trial must reach 59 FPS and p95 ≤ 20 ms.
- **Stress** measures 600 seconds after 15 seconds of warmup. Start co-op
  wave 7 immediately, keep eight active enemies and restore the AR-15 after
  RPG pickups. Hold the opening Foundry lane and renew a ten-second cloud
  five metres ahead every six seconds. Require an active central puff
  in the camera frustum with at least 45% opacity every measured frame.
  Inspect the 320 × 180 clear reference and one cloud PNG at the start
  of each minute. At least 160 of 800 central samples must change in
  brightness by more than 0.04. Replay decodes the PNGs and requires the
  same count as the live probe. Other scene changes can affect this
  comparison. Readbacks count toward frame times. Report this fixed-view
  stress workload separately from the earlier moving stress run.

Foundry uses seed 10299. Warm retains the Stage D six-leg camera route.
The probe restores health each frame and counts living, processing,
locally authoritative bots during an active match. All fixtures are offline.
They cannot establish multiplayer behavior, comfort or real audio latency.

## Evidence and replay

Save the first printed directory outside temporary storage. It contains
the harness, build SHA and flags, import and trial logs, isolated profiles,
raw JSON, sampled RSS CSV and compact per-trial summaries. Replay locally
with `python3 "$folder/verify.py" "$folder"` using that directory as
`folder`. A failed process, timeout, engine error, invalid workload,
incomplete evidence or warm target miss returns nonzero. Inspect logs for
warnings even after success.

Run `python3 -B "$qa/test_replay.py"` for portable checks. Add the path
to a successful modern E, F or H smoke folder to exercise replay rejection
on disposable copies. To reproduce the held-item fault in a disposable
build, hide the shell in `throwables.gd` even in the stocked pose.
The headless `tests/test_throwables.gd` must reject
the missing grip samples and modern F/H smoke must reject the invisible
equipped canister even though quick throws still work. Archive the faulty
revision separately since the probe ignores working tree edits.

For the separate quick-throw regression, restore the stocked pose.
In `pose()`, force the shell visible on the first quick frame only with
`kit.shell.visible = not released or (quick and t == 0)`.
Expect a failed quick handoff in the headless test and a duplicate
equipment error during modern smoke.

Raw intervals are chronological microseconds with corresponding slots
and activation flags. FPS divides frame count by summed elapsed time.
p95 and p99 use nearest rank. Intervals include pacing and submission,
without measuring GPU completion. RSS is sampled about once per second.
Summaries separate whole-process and measured-window peaks. Raw memory
rows hold elapsed microseconds, Godot static bytes and video bytes. These
counters overlap on unified memory. Never add them.
