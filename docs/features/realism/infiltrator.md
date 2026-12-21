# Stage E · Infiltrator first-person arms (#56)

The local AR-15 now equips either faction under the [existing rollout rules](light.md#activation-contract).
See the [runtime activation table](runtime.md#local-activation-in-v070) for the full kit.
Both body choices share the same grips, placement, 38 bone rests and six
[authored clips](arms.md). The Resistance GLB stays unchanged.

## Using the pair

Call `RiflePair.load_assets()` at local deployment. Its `skin` records
GameConfig.character_skin and `sleeves` is the selected PackedScene.
Use `RiflePair.create(assets)` for a fresh validated instance. The AR
runtime refreshes the selection if the operator changed before re-equip.
Preserve the existing procedural path on null. The internal armature path
`Resistance/Skeleton3D` stays common so animation channels resolve on both
rigs. Use `pair.rig`, `pair.player` and bone names for other grips. Avoid
assuming a particular mesh count or deriving faction from the armature name.

The five Infiltrator surfaces total 85,814 triangles. Each overlapping shell,
titanium edge, dorsal knuckle shield and inset red strip follows a single
bone per rigid piece. The dark glove and accordion seals deform at joints.
The strip is static emissive material with no light or gameplay signal.
The 512 px alloy tile adds tool marks and roughness variation alongside the
1K glove maps. The existing local layer, shadow and GI rules apply.

## Editable source

All geometry and maps are original BioMech War work. No external art is
required. The shared Blender 4.5.5 generator and armor.py produce a packed
editable blend, six PNGs and a metre-scale GLB outside the game tree. Omit
INFILTRATOR for the Resistance build. Keep each GLB's import preset beside it.

Use an isolated home, CFFIXED_USER_HOME and cache as in [Stage B](stage-b.md).
Set BLENDER and GODOT to the private executables. Run from the project root.

```sh
export OUT="$(mktemp -d)"
INFILTRATOR=1 "$BLENDER" -b --factory-startup --offline-mode --python-exit-code 1 -P tools/realism/arms/build.py
cp "$OUT/infiltrator.glb" assets/realism/arms/
"$GODOT" --headless --import
"$GODOT" --headless -s tests/test_infiltrator_arms.gd
"$GODOT" --headless -s tests/test_rifle_motion.gd -- --infiltrator --dense
"$GODOT" --headless -s tests/test_rifle_motion.gd -- --dense
"$GODOT" --headless -s tests/test_rifle_runtime.gd -- --infiltrator
"$GODOT" --headless -s tests/test_rifle_runtime.gd -- --infiltrator --invalid-arms --expect-fallback
"$GODOT" --headless -s tests/test_rifle_runtime.gd -- --infiltrator --realism --legacy-presentation
python3 -c 'import subprocess,sys; subprocess.run(sys.argv[1:],check=True,timeout=65)' \
  "$GODOT" --windowed --resolution 1280x720 --quit-after 150 -s tools/realism/arms/infiltrator_capture.gd
```

Godot 4.7.2 on Studio passed the alternating faction and body checks, six
roll samples per held pose and bidirectional triangle checks at 115 reload
ticks plus 17 contact samples per faction. The capture writes eleven frames
from the live manager under neutral lighting, including release, fetch and
return. Separate 720p and 1080p Metal checks kept the pink dot centered
during aim, recoil and pullback. These checks cover the AR. Recheck other
weapons with their own clearance arcs and the integrated build on the Air.
