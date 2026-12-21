# Stage F · M870

Issue #57. Slot 7 keeps its 850 ms cooldown, eight pellet rays, spread,
camera kick, 56° aim, gameplay muzzle and single ammo transfer at 2.2 s.
The adapter borrows the validated local arms from RifleRuntime. A missing
rig or legacy mode restores the original local model. Remote actors use
the [world prop](world.md). The receiver, saddle and twin tubes come from the project's M870.
Only this instance gets the shortened stock, fitted grip, action bars,
moving bolt, carrier, red hull and brass head. No new asset dependencies.

## Timing

The action and left grip move 68 mm together. The existing studio shot
contains both pump contacts at nominal 400 and 550 ms. Variant and pitch
variation move them slightly. The synthesized fallback uses 340 and 480 ms.
The pooled hull leaves CaseExit on the rear stop. The shot still starts
the flash and tracers immediately.

An immediate reload waits for the remaining forward stroke before the
support hand releases. The hand reaches the loading position in 290 ms.
Each missing round up to available reserve gets an equal share of the time
through 1.88 s. The visible shell seats 74% through each stroke, crossing
the existing seat sound once. Grip contact is at 2.10 s. A long frame can
cross several sound cues together. All shell movement is cosmetic. A swap
or quick throw discards the pose and gives no partial credit.

## Studio checks

Use an imported checkout, isolated HOME and CFFIXED_USER_HOME, Godot
4.7.2 and a 110 second timeout per invocation. Repeat the captures with
`--infiltrator` after the separator. Each OUT should contain 14 frames
through tick 195. Keep the render window visible.

```sh
for mode in --realism --legacy-presentation --missing-arms; do
  "$GODOT" --headless --quit-after 400 -s tests/test_pump.gd -- "$mode"
done
for size in 1280x720 1920x1080; do
  OUT=$(mktemp -d) "$GODOT" --windowed --resolution "$size" --audio-driver Dummy \
    --fixed-fps 60 --quit-after 350 -s tools/realism/optics/pump_capture.gd -- --realism
done
```

Compare the seeded lines across modes. Seed 5707 produced identical
muzzle, recoil, eight tracer endpoints and next RNG value across both
body choices and factions. The test covers ADS, zero shake, cover,
extraction, partial reserve, immediate reload, long frames, cancellation,
quick frag, swap, death, respawn and effect reuse.

For each rig the test skins Glove every 1/60 s through a full immediate
reload and a one-shell top-up. It uses the grip bevel's inner box and
allows for the difference between the round profiles and their 16-sided
meshes. The receiver, stock, guard, saddle, gate, barrel and magazine tube
use conservative clearance shapes. These checks bound vertex distances
at sampled frames and cannot exclude all triangle intersections. Across
532 samples, both rigs stayed within 2.77 mm at the trigger grip, 3.51 mm
at the slide and 2.14 mm at the shell. Maximum measured compression was
0.14 mm.

The live Bio-Vault check uses real input and a one-round starting fixture.
Look for the ghost ring at tick 46, rear stroke near 72, loose hull near
103 and six rounds at 195. The renderer reported the existing seven texture
RID warning on shutdown. Capture uses dummy audio. Listening, network
acceptance and Air performance remain integration checks.
