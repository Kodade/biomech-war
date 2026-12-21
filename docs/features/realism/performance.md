# Stage D · Studio rifle timings

These diagnostics compare the active Resistance AR-15 at `5c4482e` with the
round-local scene cache and impact warmup in `ab92d4b`. Both runs used
`--realism`. The v0.6.0 candidate enables the pair by default and adds
one [low-cover ray](route.md) per active physics tick after these measurements.
See [activation and rollback](light.md#activation-contract).

## Sector 7 Practice

Each process used a fresh profile and the same event probe. Fire once after
spawn protection, cycle MP5 → 1911 → M870 → M24 → AR-15 four times, restart
and repeat. Shot and return frames include the wait for the next process
frame. Equip measures the synchronous slot call. Times are milliseconds.

| Build and run | Deploy | First shot | Restart | Shot after restart | Median AR equip | Median return frame | Worst return frame |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Base 1 | 1250.0 | 83.0 | 157.4 | 15.6 | 57.9 | 62.7 | 73.6 |
| Base 2 | 1223.1 | 95.6 | 150.1 | 14.6 | 61.2 | 65.2 | 75.0 |
| Changed 1 | 1346.8 | 17.2 | 167.0 | 16.7 | 2.1 | 16.0 | 18.0 |
| Changed 2 | 1310.4 | 17.0 | 160.5 | 17.2 | 1.3 | 16.4 | 18.0 |

Separate instrumented trials showed both imported scene paths uncached on
return. Loading them took 56–72 ms combined, validation about 0.5 ms and
repeat motion setup about 0.2 ms. The local manager now holds both packed
scenes from deployment until teardown, including when opening with another
gun. Each equip still checks eligibility, instantiates a fresh pair and runs
the full asset checks. No skeleton, wall state or reload pose survives a swap.

The cold shot crossed two additional mesh pipeline compilations. Preparing a
hidden tracer alone still yielded a 108 ms shot. Registering one non-emitting
spark and dust emitter each during deployment brought that trial to 17.4 ms.
The first real impacts reuse those slots. The normal cap and subsequent lazy
growth remain in place. Deployment increased by 87–97 ms in the paired runs.
The first procedural MP5 switch still hit 89–91 ms (77–111 ms on the base).
It is separate from AR returns and remains a risk.

## Foundry FFA

Studio Mac14,13 M2 Max, macOS 26.6, Godot 4.7.2 Forward+ Metal, dummy audio,
2560 × 1664 window, reported 5120 × 2880 root texture, VSync, 60 FPS cap,
40% scale, 2× MSAA. Seed 10299, five active bots, 15 seconds warmup and 60
seconds measured per process. The route picks up the RPG around 34.7 seconds.
The timings cover both slots. RSS is sampled once per second.

| Build and run | FPS | p95 ms | p99 ms | Frames over 20 ms | Peak RSS MiB | AR segment p95 ms | RPG segment p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Base 1 | 59.970 | 19.891 | 21.719 | 165 | 622.1 | 19.890 | 19.932 |
| Base 2 | 59.974 | 20.201 | 22.371 | 201 | 622.7 | 20.126 | 20.323 |
| Base 3 | 59.988 | 20.040 | 21.889 | 189 | 615.7 | 20.359 | 19.833 |
| Changed 1 | 59.992 | 19.030 | 20.840 | 84 | 618.3 | 19.008 | 19.075 |
| Changed 2 | 59.953 | 20.027 | 22.247 | 182 | 616.4 | 19.848 | 20.193 |
| Changed 3 | 59.999 | 20.204 | 22.521 | 212 | 617.3 | 19.969 | 20.425 |

Two of three full runs still missed 20 ms p95. Each trace had one slot
transition. Splitting the intervals at that transition places both misses
in the RPG portion, without establishing a cause. Median peak static/video
counters were 105.7/887.7 MiB before and 106.4/887.7 MiB after. These
counters overlap. Both builds reported seven texture RIDs at process exit.
Studio diagnostics cannot establish the M2 Air fullscreen or smoke stress
gates. Those checks remain open. Compare three warmed five-bot runs on
the same M2 Air at 40% scale and 2× MSAA against 59 FPS and p95 ≤ 20 ms.
Record the ten-minute eight-enemy Foundry smoke run separately.

## Lifetime check

In an imported disposable copy with isolated HOME and CFFIXED_USER_HOME, run

```sh
timeout 60 "$GODOT" --headless -s tests/test_rifle_performance.gd
```

Require three round passes and no script errors. The test opens with the
MP5, checks GLB residency before input, interrupts six partial poses per
round and verifies release of each pair, both scene resources and the impact
pool. It also checks that repeated preparation leaves exactly two idle
emitters and that both rings wrap at the original cap.
