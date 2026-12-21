# Install and launch

**Current stable release: {{ release_tag }}** for macOS, Windows and Linux. The download includes everything needed to play. You do not need Godot or any developer tools.

## Download

1. Open the [download page](https://biomechwar.kodade.com/#download). It highlights the file for your system.
2. Select your platform. The link opens the matching file from the [latest GitHub release](https://github.com/Kodade/biomech-war/releases/latest).

| System | File | Notes |
| --- | --- | --- |
| macOS, Apple Silicon or Intel | `BioMechWar-{{ release_tag }}-macOS-signed.dmg` | Developer ID–signed and notarized by Apple |
| Windows 10/11, 64-bit | `BioMechWar-Windows.zip` | Signed `BioMechWar.exe` inside |
| Linux, x86_64 | `BioMechWar-Linux.tar.gz` | Needs a Vulkan-capable graphics driver |

## macOS

1. Open the downloaded `.dmg`.
2. Drag **BioMech War** into **Applications**.
3. Eject the disk image, then open **BioMech War** from Applications or Launchpad.

**Expected result:** the main menu appears with the version badge **{{ release_tag }}**. macOS may ask once whether to open an app downloaded from the internet. Select **Open**.

Ignore any Mac `.zip` attached to older releases. Those were signing inputs and can report an invalid signature.

## Windows

1. Right-click `BioMechWar-Windows.zip` and choose **Extract All…** into a new folder, for example `Documents\BioMech War`.
2. Open that folder and run `BioMechWar.exe`. Keep the other extracted files beside it.

**Expected result:** the main menu appears. If Windows Defender Firewall asks about network access when you first host, allow **Private networks** so friends on your Wi-Fi can join.

Do not run the game from inside the ZIP preview. Extract it first.

## Linux

In a terminal, from the folder that holds the download:

```bash
mkdir biomech-war
tar -xzf BioMechWar-Linux.tar.gz -C biomech-war
cd biomech-war
./BioMechWar.x86_64
```

**Expected result:** a 1280 × 720 window opens on the main menu.

## If the system blocks the game

- **macOS says the app is damaged or cannot be verified:** delete it, download the `.dmg` again from the official release and drag a fresh copy to Applications. Check that the file name ends in `-macOS-signed.dmg`.
- **Windows SmartScreen warns about an unrecognized app:** check that the file came from `github.com/Kodade/biomech-war/releases`. The executable is Authenticode-signed by the project.
- **Any invalid signature or checksum mismatch:** stop and [report it](https://github.com/Kodade/biomech-war/issues). Keep your system protections enabled.

## Updating

The main menu checks GitHub for a newer stable release. When one exists, it shows **UPDATE AVAILABLE (vX.Y.Z) — CLICK TO DOWNLOAD**. Select it, then install the new version the same way:

- **macOS:** drag the new app into Applications and choose **Replace**.
- **Windows and Linux:** extract into a fresh folder, or replace the old files.

Your callsign, settings, saved kits and career totals are stored separately and carry over. For online play, **everyone must run the same version**.

If you installed a test build such as v0.5.0-rc.1, install the stable release manually. The update notice does not treat a release candidate as older.

## Where your settings live

The game saves your profile, saved kits, arena rotation and Weekly Route times in its user data folder:

- **macOS:** `~/Library/Application Support/Godot/app_userdata/BioMech War/`
- **Windows:** `%APPDATA%\Godot\app_userdata\BioMech War\`
- **Linux:** `~/.local/share/godot/app_userdata/BioMech War/`

`profile.cfg` holds your settings and career totals. To start fresh, quit the game and move that file somewhere safe. The game creates a new one on the next launch.

## Restore the previous look

The default presentation includes first-person arms, updated operator and bot models, arena lighting and surface details, impact effects and case sounds. To play one session with the earlier presentation, quit the game and launch it with an extra option:

- **macOS (Terminal):** `open -a "BioMech War" --args -- --legacy-presentation`
- **Windows (PowerShell, in the game folder):** `.\BioMechWar.exe -- --legacy-presentation`
- **Linux (in the game folder):** `./BioMechWar.x86_64 -- --legacy-presentation`

Launch normally next time to return to the new visuals. Each player chooses independently. Aim, damage and timing are the same in both presentations.

**Next:** [Your first match](first-match.md)
