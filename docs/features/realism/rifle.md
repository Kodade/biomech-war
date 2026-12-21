# Stage B · Local AR-15

This is the local Resistance first-person asset. No runtime loader, arms, fixed reticle,
world prop, animation clock or collision lives here. Keep the procedural
fallback and remote path independent.

## Rebuild

All geometry, finishes and masks are original project work. The editable
source is `tools/realism/rifle/build.py`. It uses the project's procedural
model as a dimensional reference. No downloaded geometry, scans, logos,
photographs or third-party textures were used. The generated files carry
the project's rights, with no separate asset license or attribution needed.

From the project root with Blender 4.5.5 LTS and Godot 4.7.2, set
`BLENDER` and `GODOT` to their executables. Use a disposable profile.

```sh
out=$(mktemp -d)
"$BLENDER" --background --factory-startup --offline-mode --python-exit-code 1 \
  --python tools/realism/rifle/build.py -- "$out" 1024
cp "$out/ar15.glb" assets/realism/rifle/
"$GODOT" --headless --import
"$GODOT" --headless --script res://tests/test_rifle_asset.gd
```

The script converts millimeters to meters, exports Y-up with applied
geometry and tangents, and leaves the source PNGs in the output directory.
For manual edits run the script with an interactive Blender session and
save a working copy outside the project. Select linked geometry to isolate
individual solids. Preserve the import sidecar and post-import script.
They keep the images embedded, enable vertex tint and put all four draws
on layer 2 with GI and shadow casting disabled.

## Finish and camera review

Seed 729 generates a tangent normal field and packed roughness (G) and
metallic (B) bands for polymer, paint, steel and polished edges. UVs reuse
the bands at a common density. Short rays bake cavity darkening into vertex
color within each assembly. The lens uses vertex alpha to thin its coating
toward the center. Keep matching samplers on packed channels.

Use 2048 instead of 1024 in a separate output directory for the reference.
The 1K version averages the same 2K sources before export. In neutral
1280 × 720 Player camera captures, 2K added no clear readable detail to
the hood, charging handle or magazine. The 1K GLB is 8.35 MB versus
17.97 MB at 2K. Full-frame normalized RMS differences at the default
render scale were 0.00405 at hip and 0.00113 rolled. These include the
plain background. Check again in motion with the arms and arena lights.

## Animation contract

Instance as an identity sibling of the arms under the local carry root.
All points are direct children in meters, forward −Z, up +Y. Only the
grips have a rest rotation. Sample offsets from rest every frame and
restore them on cancel, death and swap.

| Child | Rest position | Use |
| --- | --- | --- |
| GripRight | (0, −.082, .102) | −22° X, 32 × 105 × 44 mm grip |
| GripLeft | (0, .006, −.213) | −90° X, 48 mm fore-end |
| MagWell | (0, −.035, −.035) | Top of 26 × 62 mm body, 140 mm arc, 0.45 rad bend |
| Magazine | Identity | Translate down before swinging clear. Rotate about MagWell if needed |
| Action | Identity | Charging handle travels up to +.055 Z |
| Sight | (0, .082, .01) | Aim reference. Stage C clips the dot to the clear aperture at Z −.010 |
| Muzzle | (0, .014, −.530) | Local effects only |
| CaseExit | (.031, .016, −.010) | Right-side case origin |

For review use hip (.24, −.20, −.44) at 78° and ADS (0, −.082, −.28)
at 56°. Stage A roll adds (.005, .078, −.10), rotates −.82 rad about Z
and offsets Magazine (−.018, −.123, .008) at full extraction. The collapsed
stock ends at +.225 Z, leaving 55 mm to the ADS camera and 315 mm at full
roll. Recheck clearance with recoil and the final hand poses at integration.
