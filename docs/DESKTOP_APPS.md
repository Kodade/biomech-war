# Building Standalone Desktop Apps (macOS, Windows & Linux)

Once you're ready to send **BioMech War** to your friend so they can double-click and play **without installing Godot**, export a standalone desktop app using the presets in `export_presets.cfg`.

## One-Time Setup: Install Godot Export Templates

Godot needs its official export templates (~900 MB, downloaded once):

1. Open **Godot 4** → open `biomech-war/project.godot`.
2. Top menu: **Editor → Manage Export Templates...**
3. Click **Download and Install** (matching your installed Godot version).

## Export via One Command

From the `biomech-war` repo root:

```bash
# macOS Universal (.dmg / .app)
./scripts/build_desktop.sh macos

# Windows 64-bit (.exe)
./scripts/build_desktop.sh windows

# Linux 64-bit (.x86_64)
./scripts/build_desktop.sh linux

# All three platforms
./scripts/build_desktop.sh all
```

Built apps land in `builds/`:
- `builds/macos/BioMechWar.dmg`
- `builds/windows/BioMechWar.exe`
- `builds/linux/BioMechWar.x86_64`

## Sending to a Friend (First-Launch OS Prompts)

Because indie builds aren't code-signed with an Apple Developer or Windows Authenticode certificate yet:

- **macOS:** Right-click **BioMechWar.app** → **Open** → click **Open** once (or run `xattr -cr /Applications/BioMechWar.app`).
- **Windows:** Click **More info → Run anyway** on the SmartScreen prompt once.
- **Linux:** Run `chmod +x BioMechWar.x86_64 && ./BioMechWar.x86_64`.

## Attaching Builds to a GitHub Release

Once built, you can attach the `.dmg`, `.exe`, and `.x86_64` binaries directly to a GitHub Release so your friend can download them from a single link:

```bash
gh release upload v0.1.2 builds/macos/BioMechWar.dmg builds/windows/BioMechWar.exe
```
