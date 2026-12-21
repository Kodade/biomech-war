# Stage I desktop export smoke

Run from the source commit used for a trusted, fresh export. Use Python 3.12+
and the Godot 4.7.2 editor. Export `GODOT` as the absolute editor path and
set `export GODOT_BIN="$GODOT"` for the desktop build script. After
[building desktop packages](../../DESKTOP_APPS.md), run this in Bash.

```bash
set -eu
dist="$(mktemp -d)"
cp builds/macos/BioMechWar-macOS.zip builds/windows/BioMechWar-Windows.zip \
   builds/linux/BioMechWar-Linux.tar.gz "$dist/"
python3 -X utf8 tools/desktop/smoke.py "$dist" "$(git rev-parse HEAD)" --godot "$GODOT"
```

For an existing export, point the command at the directory with all three
archives and use the full exported commit SHA. Verify downloaded archives
against an independently pinned manifest first. The source notice identifies
the build but cannot authenticate it. The harness executes package code.

Omit `--godot` for native startup only. On a disposable Windows runner use
`python -X utf8 tools/desktop/smoke.py dist $env:TARGET_SHA` in PowerShell.
Use a fresh OS account or disposable runner because Windows can resolve
profile folders independently of environment variables. On macOS the tool
uses unzip and codesign to ad hoc sign and verify a temporary app copy.
Keep the original archives for signing.

Each invocation prints a private evidence directory. Check console.log and
godot.log under each case. The runner uses a fresh profile per process,
180 frames and a 65-second deadline. A warning, error, nonzero exit or
missing success marker fails the run. Failures include the last 12 lines
(up to 1,500 characters) from each log. Remove the evidence after review.

- Native and editor menu checks pass `--desktop-smoke` after `--`. After
  regular menu setup the game reports `DESKTOP_SMOKE menu_ready mode=REALISM`
  by default or `DESKTOP_SMOKE menu_ready mode=LEGACY` with
  `--legacy-presentation`. The mode comes from the live presentation switch.
  Both the scene load and matching ready line are required. Normal launches
  omit the diagnostic. Release templates restrict scene overrides.
- With the editor, all three packs run outside the checkout. Checks cover
  notices, source, versions, exclusion of development tools, imported rig and poses, Bio-Vault scene and
  shaders, light, stride, low cover and procedural rollback. Invalid and
  missing import cases use the packaged runtime test and disposable copies.
- The Windows release job checks the same run's unsigned export against the
  export job's manifest digest before launching it. It runs separately from
  signing. Publication requires both startup and existing signing checks.
  A failed smoke can leave a draft. The job needs the tooling at the tagged
  commit. It does not launch the repackaged signed executable.

Run `python3 -B tools/desktop/test_smoke.py` with Bash and sha256sum for
offline failure cases. Run `actionlint .github/workflows/release-desktop.yml`
and `bash tests/test_release_desktop.sh` on Linux. Repeat the full pack matrix
on the final release commit. Native startup on each OS, rendered quality, physical input,
frame times, network rematches and signed installer acceptance need separate
evidence. Headless pack checks alone cannot establish those results.
