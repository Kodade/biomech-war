# Install BioMech War

Choose your platform on the [downloads page](https://biomechwar.kodade.com/#download) or open the [latest GitHub release](https://github.com/Kodade/biomech-war/releases/latest). The game includes Godot.

- **macOS (Apple Silicon and Intel)** — Open `BioMechWar-<tag>-macOS-signed.dmg`, drag **BioMech War** into **Applications**, eject the disk image and launch the app. Ignore Mac ZIPs attached to older releases. They can have invalid signatures.
- **Windows (x86_64)** — Extract `BioMechWar-Windows.zip` into a new folder and run the Authenticode-signed `BioMechWar.exe` inside it.
- **Linux (x86_64)** — In the download directory, run the following commands.

```bash
mkdir biomech-war
tar -xzf BioMechWar-Linux.tar.gz -C biomech-war
cd biomech-war
./BioMechWar.x86_64
```

If the operating system blocks a download or reports an invalid signature, stop. Check the filename and release, then [report the problem](https://github.com/Kodade/biomech-war/issues) if it persists. Keep system protections enabled.

[Licenses and source information](LICENSING.md) are included with each distribution.

## Restore the previous look

Desktop v0.9.0 enables first-person arms, updated operator and bot models, arena lighting and surface details, impact effects and case sounds by default. Quit the game and run the command for your platform to restore the previous presentation for one session. On Windows and Linux, start in the extracted game folder.

- **macOS (Terminal)** — `open -a "BioMech War" --args -- --legacy-presentation`
- **Windows (PowerShell)** — `.\BioMechWar.exe -- --legacy-presentation`
- **Linux (Terminal)** — `./BioMechWar.x86_64 -- --legacy-presentation`

Launch normally next time to use the new visuals again. Other players can choose independently.

## Build locally

From a Git checkout, install the [standard Godot 4.7.2 editor](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) and matching templates under **Editor → Manage Export Templates → Download and Install**. In Bash with Git, zip, unzip and tar installed, run `./scripts/build_desktop.sh all`. Substitute `linux`, `windows` or `macos` for a single target. Set `GODOT_BIN` to the editor executable if needed.

The script imports the project and packages each build under `builds/<platform>/`. The Linux archive is ready to test. The Windows and Mac ZIPs are unsigned signing inputs. For local play on those platforms, open `project.godot` in the editor and press **F5**.

## Release checks

The desktop workflow verifies the tag, commit and game version, packages all three platforms and attaches Linux to a draft. It checks the export manifest before signing. Windows signing verifies Authenticode before repacking the ZIP. Mac signing verifies, notarizes and staples both the app and disk image.

On tag pushes and manual retries, only an exact `vX.Y.Z` tag with three numeric components can publish as latest. Tags with a suffix, including `v0.5.0-rc.1`, stay in draft with the prerelease flag set.

Both paths require both signing jobs, the original tag commit and exactly three draft assets whose downloaded hashes match the Linux export and signed outputs. An unexpected asset, including a leftover Mac ZIP, blocks publication. Review the draft before retrying.

## Manual macOS recovery

On a Mac with the Developer ID Application identity unlocked, the `kodade-notarize` keychain profile and authenticated GitHub CLI, download the **biomech-war-desktop-builds** artifact from the matching Actions run. Use the SHA-256 of `checksums.sha256` printed by that run's **Record desktop SHA-256 checksums** step. Obtain it independently from the job log.

```bash
gh run download "$RUN_ID" -n biomech-war-desktop-builds -D "$ARTIFACT_DIR"
./scripts/sign_macos_dmg.sh "$TAG" "$ARTIFACT_DIR" "$MANIFEST_SHA"
```

Set the four variables to the run ID, a fresh directory, the release tag and the logged digest. The script checks the manifest, files and source commit, then uses the same signing and notarization steps as CI. It uploads only the verified DMG to an existing draft. Manual recovery leaves the draft unpublished. Restore CI signing and rerun the workflow to pass all publication checks.
