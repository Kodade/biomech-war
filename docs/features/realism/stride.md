# Stage C · Local carry and sound

Set `Player.realism_active` only while the local imported AR pair is in use.
It defaults to false. Switching paths or respawning resets carry. Add
`Player.realism_carry(delta: float, aiming: bool) -> Vector3` once per frame
to the pair's base translation in camera space. It already includes ADS
attenuation and the saved shake scale. The existing camera animation remains
independent because changing camera position would move the shot origin.

After movement, horizontal distance in body space advances one plant every
2.79 m walking, 2.94 m sprinting or 2.09 m crouching. Slow input takes longer.
The first plant comes after half a step. The hands settle a tenth of a step
later. Air stops the clock and external position changes discard the old phase.
A hard landing consumes the contact and adds a single decaying compression.
The existing surface boot and delayed strap recording (fabric plus hardware)
play together, with a quieter strap when crouched. Spatial footsteps still
use the original timer. Zero shake silences motion only.

Call `AudioManager.play_rifle_contact(cue: String)` once on each forward
crossing in the local reload timeline. Skip the generic `play_reload()` on
this path. The five synthesized Foley sounds are `release` (catch), `out`
(scrape), `seat` (magazine impact), `bolt` (slide and stop, empty only) and
`grip` (glove). No timers schedule future sounds. On cancellation stop
emitting crossings. Unknown names are ignored.

## Focused checks

Run Godot 4.7.2 with `--headless -s tests/test_realism_stride.gd` in an
imported checkout with a disposable profile. At 30, 60 and 120 Hz the
three-second walk, sprint, crouch and slow-stick trials produced 7, 9, 5
and 1 contacts. At the Stage B hip depth and 78° vertical FOV, projected
support grip travel was 4.76 px at 720p. Confirm actual palm travel with
the integrated camera and pair.

The Studio capture used AudioEffectRecord on Foley with no music. It
exercised one second each of walking, sprint and crouch, a metal landing,
then the five contacts in the order above spaced 400 ms apart for review.
The dummy audio driver has its own clock. Use the physics tests for timing
and the integrated route for reload synchronization and cancellation.
