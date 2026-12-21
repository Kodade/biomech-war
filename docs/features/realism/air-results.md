# M2 Air realism measurements

The [follow-up](follow-up.md) covers the underlying changes. **Every first switch on the corrected build stayed below 33 ms.** All three modern five-bot trials met the frame-rate and p95 targets. The legacy control needed a fresh set after two misses.

## Builds and conditions

Use Godot 4.7.2, Forward+ Metal, 40% 3D scale and 2× MSAA. The 720p test uses the same benchmark on all revisions. The separate [Stage H procedure](perf-qa.md) uses the built-in M2 Air screen at 2940 × 1912, a 2940 × 1846 fullscreen window and a reported 6753 × 3796 root texture. Use AC power, an unlocked local session and no physical input. Recheck thermal conditions, display and background load after cooling between commands. Replay the saved evidence with the verifier from its own revision. The throw probe changed between the baseline and the first fix.

- **b9a1935** is the unchanged control with the same game code as v0.9.1.
- **0a6897d** is the original fix, identical in game code to the first merge at 6b33101. Legacy mode still built the M24 meshes during first equip.
- **67411dd** prepares the existing procedural geometry during legacy deployment too. The temporary models are freed before play. Overrides, aiming, shot spread and animation state still belong to the equipped instance.

## Switch results

Run the [five-slot sequence](follow-up.md) in the same order on every revision. There were nine baseline 720p misses, all on first use in modern mode. The slowest was the M870 at 107.656 ms. Its synchronous equip cost 12.516 ms, followed by 86.280 ms before pre-draw. On the corrected build, the slowest first switch took 22.929 ms. All 240 switches passed. The slowest repeat was a legacy M870 after reloading the scene, at 32.190 ms.

Modern median deployment increased from 1,662.88 to 1,859.57 ms. Median time to unprotected play increased from 4,062.803 to 4,257.000 ms. Legacy median deployment went from 1,384.98 to 1,337.09 ms. At 720p the slowest first shot on the corrected build took 18.22 ms across initial loads and redeployments. In fullscreen the first-shot maxima were 20.680 ms modern and 20.354 ms legacy. The largest resident set was 598.1 MiB on the corrected 720p runs. Process and scene times are separate from the input-to-next-frame switch budget.

In fullscreen, the original fix missed on the legacy M24 at 39.030 ms, including 24.704 ms in equip. Repeating that switch after the legacy correction took 16.637 ms, including 2.213 ms in equip. The largest corrected first switches were 28.006 ms modern and 19.093 ms legacy. All 320 corrected switches passed. Background load changed during the baseline events run, so these are individual measurements. They do not isolate the cost of a particular graphics driver operation.

The short Studio instrumentation check on 67411dd had first-switch maxima of 20.971 ms modern and 27.131 ms legacy. One legacy repeat on lap three, slot 6 took 33.304 ms, including 0.556 ms in equip. This sample is outside the first-switch measurement.

## Warm results and exclusions

The first corrected legacy set recorded 60.000, 59.999 and 56.883 FPS with p95 of 20.003, 19.985 and 21.753 ms. Trials one and three missed. The live runner and replay both rejected that set. All three processes were repeated after a five-minute cooldown. The passing table below uses the complete retry. The timing evidence cannot establish why the earlier trio missed or exclude a repeat under sustained load. The separate modern set passed on its first attempt.

An early 720p baseline archive stopped before import under background load. For subsequent runs, the extra preflight sampled CPU five times across all eight cores and required a median of at most 20% and a peak of at most 30%. The Stage H runner kept its original checks. Other preflight stops for input or background work produced no measurements. No successful trial was substituted into a failed set. Both presentations continued to report seven texture handles at shutdown.

### 720p first switches

M means modern and L means legacy. Each number identifies a fresh process. Load and reload show lap zero before and after reloading the scene in that process. Deploy measures scene load to first draw, fire measures the first shot after protection, repeat is the median of laps 1–3, and the percentiles cover all 20 switches in that deployment. All times are milliseconds.

Process | MP5 | 1911 | M870 | M24 | AR-15 | Deploy | Fire | Repeat | p95 | p99
--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---:
b9a1935 M1 load | 87.225 | 20.696 | 107.656 | 46.64 | 11.691 | 1721.99 | 16.38 | 16.11 | 87.225 | 107.656
b9a1935 M1 reload | 19.734 | 15.481 | 15.14 | 16.806 | 14.825 | 156.46 | 17.38 | 15.166 | 16.984 | 19.734
b9a1935 L1 load | 23.805 | 23.674 | 16.387 | 16.466 | 15.592 | 1357.54 | 16.64 | 16.611 | 23.674 | 23.805
b9a1935 L1 reload | 17.113 | 17.203 | 17.225 | 17.295 | 16.805 | 124.31 | 16.98 | 17.027 | 18.027 | 18.452
b9a1935 L2 load | 17.795 | 18.451 | 21.16 | 17.209 | 14.822 | 1384.98 | 16.75 | 16.432 | 18.451 | 21.16
b9a1935 L2 reload | 17.084 | 16.797 | 16.411 | 16.776 | 13.564 | 129.09 | 16.59 | 16.397 | 17.173 | 17.853
b9a1935 M2 load | 101.435 | 16.011 | 103.172 | 39.041 | 11.023 | 1625.77 | 14.95 | 17.01 | 101.435 | 103.172
b9a1935 M2 reload | 14.78 | 17.512 | 15.325 | 15.319 | 14.703 | 167.12 | 17.02 | 16.276 | 17.1 | 17.512
b9a1935 M3 load | 79.984 | 21.641 | 101.426 | 44.063 | 12.122 | 1662.88 | 15.98 | 16.372 | 79.984 | 101.426
b9a1935 M3 reload | 17.885 | 17.432 | 17.142 | 17.416 | 16.867 | 162.78 | 17.1 | 16.993 | 17.885 | 17.958
b9a1935 L3 load | 21.356 | 17.215 | 18.452 | 22.997 | 14.882 | 1507.83 | 15.71 | 16.704 | 21.356 | 22.997
b9a1935 L3 reload | 15.99 | 17.258 | 16.203 | 16.573 | 16.706 | 104.83 | 15.22 | 17.102 | 17.643 | 19.547
0a6897d M1 load | 20.879 | 17.071 | 11.91 | 16.72 | 15.873 | 1922.43 | 19.81 | 16.055 | 18.261 | 20.879
0a6897d M1 reload | 20.118 | 16.536 | 18.922 | 14.528 | 17.148 | 157.98 | 16.88 | 16.415 | 18.922 | 20.118
0a6897d L1 load | 26.789 | 18.422 | 16.96 | 11.738 | 19.278 | 1456.6 | 16.83 | 18.366 | 20.029 | 26.789
0a6897d L1 reload | 17.39 | 18.65 | 15.297 | 16.663 | 16.864 | 126.19 | 15.53 | 16.259 | 17.39 | 18.65
0a6897d L2 load | 17.284 | 17.18 | 17.67 | 16.898 | 22.215 | 1558.35 | 18.56 | 16.403 | 17.67 | 22.215
0a6897d L2 reload | 16.852 | 16.714 | 17.416 | 17.436 | 17.364 | 130.21 | 17.67 | 17.471 | 17.941 | 18.7
0a6897d M2 load | 18.278 | 21.679 | 11.789 | 17.914 | 17.026 | 1795.3 | 11.07 | 16.636 | 18.536 | 21.679
0a6897d M2 reload | 13.975 | 15.518 | 16.337 | 14.985 | 14.802 | 219.51 | 17.18 | 16.009 | 16.646 | 17.347
0a6897d M3 load | 22.857 | 26.858 | 21.704 | 16.238 | 16.76 | 2003.76 | 17.68 | 16.292 | 22.857 | 26.858
0a6897d M3 reload | 17.244 | 17.946 | 17.93 | 16.437 | 15.424 | 147.5 | 15.18 | 16.888 | 17.93 | 17.946
0a6897d L3 load | 28.231 | 19.018 | 16.134 | 18.011 | 13.265 | 1487.22 | 17.38 | 17.082 | 19.216 | 28.231
0a6897d L3 reload | 17.489 | 17.585 | 15.561 | 12.565 | 16.934 | 128.09 | 15.23 | 15.92 | 17.489 | 17.585
67411dd M1 load | 18.354 | 22.929 | 8.196 | 16.577 | 16.695 | 1886.51 | 16.01 | 17.068 | 18.354 | 22.929
67411dd M1 reload | 18.272 | 16.397 | 17.145 | 17.043 | 16.7 | 175.26 | 14.72 | 16.831 | 17.522 | 18.272
67411dd L1 load | 15.211 | 14.988 | 17.132 | 14.163 | 16.298 | 1304.66 | 16.87 | 16.963 | 17.723 | 18.219
67411dd L1 reload | 15.836 | 16.726 | 15.742 | 17.103 | 16.547 | 124.31 | 16.88 | 14.241 | 19.269 | 32.19
67411dd L2 load | 15.787 | 16.199 | 18.076 | 21.312 | 17.016 | 1360.58 | 16.92 | 16.424 | 18.234 | 21.312
67411dd L2 reload | 15.713 | 16.929 | 16.648 | 17.412 | 16.204 | 128.08 | 17.15 | 16.803 | 17.455 | 17.629
67411dd M2 load | 18.53 | 19.418 | 22.303 | 18.037 | 15.918 | 1778.38 | 18.03 | 16.493 | 19.418 | 22.303
67411dd M2 reload | 17.647 | 15.795 | 15.316 | 15.713 | 16.713 | 173.73 | 18.22 | 16.498 | 17.504 | 17.647
67411dd M3 load | 16.894 | 22.01 | 16.123 | 16.427 | 15.969 | 1859.57 | 16.37 | 16.695 | 17.71 | 22.01
67411dd M3 reload | 17.79 | 15.289 | 14.829 | 14.773 | 16.034 | 176.42 | 16.4 | 15.908 | 17.385 | 17.79
67411dd L3 load | 16.622 | 16.038 | 10.641 | 15.96 | 15.232 | 1337.09 | 15.17 | 16.415 | 17.688 | 18.87
67411dd L3 reload | 16.834 | 17.458 | 16.908 | 16.337 | 14.894 | 129.32 | 15.99 | 16.748 | 17.615 | 18.839

### Fullscreen first switches

The columns are slot numbers. R is Human Resistance and I is Biomech Infiltrator. Only the first R cold row per build and mode starts a new process. Each launch covered 44 shots and 12 quick throws. The R-6 deployments have no switches.

Deployment | 2 | 3 | 7 | 8 | 4 | 9 | 5 | 6 | 10 | 1
--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---:
b9a1935 L R cold | 31.847 | 27.608 | 22.865 | 27.691 | 24.176 | 31.883 | 30.914 | 25.263 | 23.938 | 16.938
b9a1935 L R restart | 16.085 | 19.284 | 14.042 | 14.102 | 17.516 | 13.191 | 14.253 | 16.268 | 17.213 | 16.481
b9a1935 L I cold | 16.438 | 17.546 | 17.155 | 16.239 | 16.079 | 16.209 | 14.177 | 17.942 | 18.345 | 15.036
b9a1935 L I restart | 15.954 | 17.937 | 13.63 | 15.688 | 15.986 | 17.468 | 16.334 | 17.401 | 16.632 | 16.309
b9a1935 M R cold | 99.73 | 26.076 | 103.967 | 45.618 | 31.083 | 32.589 | 16.392 | 16.046 | 14.965 | 16.642
b9a1935 M R restart | 15.335 | 15.236 | 14.341 | 15.463 | 16.045 | 18.311 | 16.714 | 17.036 | 16.483 | 16.235
b9a1935 M I cold | 16.744 | 26.528 | 17.099 | 15.119 | 13.591 | 21.013 | 15.618 | 15.14 | 15.763 | 16.581
b9a1935 M I restart | 17.709 | 15.938 | 15.833 | 16.307 | 15.866 | 18.834 | 15.728 | 16.171 | 16.943 | 16.671
0a6897d L R cold | 31.898 | 26.003 | 24.442 | 39.03 | 28.419 | 30.404 | 26.015 | 23.094 | 26.972 | 15.099
0a6897d L R restart | 16.829 | 16.712 | 16.228 | 16.455 | 15.743 | 16.957 | 14.189 | 14.543 | 17.083 | 16.005
0a6897d L I cold | 17.405 | 14.097 | 16.949 | 15.765 | 16.04 | 17.524 | 16.987 | 19.347 | 18.588 | 17.904
0a6897d L I restart | 16.255 | 17.296 | 15.473 | 16.365 | 15.933 | 17.22 | 15.369 | 14.936 | 15.039 | 15.884
0a6897d M R cold | 15.552 | 17.945 | 15.814 | 16.094 | 19.466 | 29.736 | 15.199 | 13.922 | 16.701 | 17.435
0a6897d M R restart | 19.07 | 15.519 | 14.748 | 14.045 | 15.065 | 17.187 | 17.775 | 14.618 | 14.812 | 18.008
0a6897d M I cold | 17.356 | 17.609 | 14.947 | 15.896 | 14.735 | 17.138 | 13.573 | 15.315 | 16.056 | 16.132
0a6897d M I restart | 17.601 | 17.518 | 16.634 | 15.528 | 15.914 | 17.353 | 15.555 | 14.738 | 16.669 | 14.147
67411dd L R cold | 17.621 | 17.404 | 17.998 | 16.637 | 15.727 | 16.941 | 17.358 | 13.905 | 17.503 | 16.518
67411dd L R restart | 18.919 | 9.503 | 17.437 | 15.453 | 15.43 | 16.594 | 17.256 | 16.203 | 17.103 | 17.143
67411dd L I cold | 13.492 | 17.125 | 18.422 | 16.793 | 16.747 | 17.23 | 15.346 | 19.093 | 16.861 | 17.155
67411dd L I restart | 15.912 | 14.673 | 16.407 | 16.98 | 16.296 | 16.213 | 17.466 | 16.758 | 15.938 | 16.983
67411dd M R cold | 15.435 | 19.897 | 15.43 | 15.452 | 28.006 | 22.154 | 16.833 | 15.736 | 17.01 | 17.049
67411dd M R restart | 17.524 | 14.953 | 16.188 | 14.698 | 17.071 | 16.577 | 13.619 | 14.698 | 16.608 | 15.785
67411dd M I cold | 15.195 | 20.746 | 14.762 | 14.668 | 17.03 | 17.102 | 14.468 | 12.843 | 15.856 | 16.539
67411dd M I restart | 19.098 | 14.525 | 17.293 | 14.508 | 14.044 | 15.694 | 14.787 | 14.766 | 14.995 | 15.831

### Five-bot warm trials

Three fresh processes per set. Each had 15 seconds of warmup and 60 measured seconds. Slot columns count frames. RSS is the measured window peak in MiB.

Build | Trial | FPS | p95 | p99 | AR-15 | RPG | RSS
--- | ---: | ---: | ---: | ---: | ---: | ---: | ---:
b9a1935 L | 1 | 59.985 | 19.756 | 21.319 | 2082 | 1518 | 586.5
b9a1935 L | 2 | 59.998 | 19.553 | 21.353 | 2082 | 1518 | 586.2
b9a1935 L | 3 | 59.997 | 19.728 | 21.351 | 2082 | 1518 | 587.8
b9a1935 M | 1 | 59.969 | 19.106 | 20.81 | 2082 | 1517 | 602.4
b9a1935 M | 2 | 59.966 | 19.004 | 20.576 | 2082 | 1516 | 598.0
b9a1935 M | 3 | 59.966 | 19.013 | 20.275 | 2082 | 1516 | 606.3
67411dd L | 1 | 59.999 | 19.358 | 20.9 | 2082 | 1518 | 605.0
67411dd L | 2 | 59.966 | 19.59 | 21.241 | 2082 | 1516 | 587.6
67411dd L | 3 | 59.979 | 19.481 | 21.247 | 2081 | 1519 | 588.5
67411dd M | 1 | 59.984 | 19.142 | 20.503 | 2082 | 1518 | 613.0
67411dd M | 2 | 59.985 | 19.173 | 20.249 | 2082 | 1518 | 611.3
67411dd M | 3 | 59.189 | 19.635 | 21.381 | 2081 | 1471 | 611.6

### Ten-minute smoke trials

The baseline kept eight enemies active over 15,321 frames and renewed the cloud every six seconds. All ten images showed dense smoke with the diagonal cut visible over the weapon. Background CPU sampled every ten seconds had a 5.0% median and a 29.76% peak across eight cores. No thermal warning was reported. These samples do not establish equal chip temperatures. RSS is the measured peak in MiB. Each minute counts intervals by start time. Changed/800 measures the central samples whose brightness differed from the clear reference.

The corrected modern attempt lost focus after five measured minutes. Physical input interrupted the retry. Each attempt saved six of ten cloud images. Neither produced a complete timing file. The console locked before a fresh trial. Complete the corrected modern run and both legacy runs before comparing presentations. This baseline alone cannot establish an improvement or the separate 60 FPS stress goal.

Build | FPS | p95 | p99 | Frames | RSS
--- | ---: | ---: | ---: | ---: | ---:
b9a1935 M | 25.535 | 54.513 | 62.705 | 15321 | 631.0

Build | Minute | FPS | p95 | p99 | Changed/800
--- | ---: | ---: | ---: | ---: | ---:
b9a1935 M | 1 | 30.920 | 42.608 | 44.997 | 759
b9a1935 M | 2 | 30.743 | 42.613 | 44.902 | 767
b9a1935 M | 3 | 25.266 | 55.909 | 64.561 | 788
b9a1935 M | 4 | 24.137 | 55.156 | 60.511 | 788
b9a1935 M | 5 | 24.107 | 56.758 | 64.947 | 785
b9a1935 M | 6 | 24.090 | 56.564 | 63.34 | 785
b9a1935 M | 7 | 24.327 | 54.456 | 60.358 | 787
b9a1935 M | 8 | 24.212 | 54.734 | 64.135 | 785
b9a1935 M | 9 | 23.714 | 56.682 | 64.193 | 786
b9a1935 M | 10 | 23.829 | 57.07 | 65.435 | 787
