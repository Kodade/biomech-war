# Troubleshooting

Find your symptom, try the fix, then check the expected result. If nothing works, [open an issue](https://github.com/Kodade/biomech-war/issues) with your platform, game version (shown on the main menu) and what you tried. Keep room codes and IP addresses private.

## Installing and launching

| Symptom | Fix |
| --- | --- |
| macOS says the app is damaged or cannot be verified | Delete the app, download `BioMechWar-{{ release_tag }}-macOS-signed.dmg` again from the [release page](https://github.com/Kodade/biomech-war/releases/latest) and drag a fresh copy to Applications. Do not use a Mac `.zip` from an older release. |
| Windows warns about an unrecognized app | Check that the ZIP came from the official release page. Extract the whole ZIP before running `BioMechWar.exe`. |
| Linux: `Permission denied` | Run `chmod +x BioMechWar.x86_64` in the game folder, then start it again. |
| Linux: the window does not open or reports a Vulkan error | Install or update your GPU's Vulkan driver, then try again |
| The main menu shows an old version | You launched an older copy. On macOS, replace the app in Applications. On Windows and Linux, run the newest extracted folder. |

## Stutter or low frame rate

- **A hitch on the first weapon swap** should be less noticeable in v0.9.2. The game now prepares weapon models during deployment, so the map may take a little longer to load. If a swap still stalls, report the weapon and whether it happens again on the same map.
- **A pause while a map loads for the first time** can happen while the graphics driver prepares shaders. The next load is quicker.
- **Low frame rate all the time:** open **SETTINGS → GRAPHICS**, choose **Performance**, then lower **3D Render Scale**. See [Finding a good setting](settings.md#finding-a-good-setting).
- **Drops in heavy smoke with many bots:** use fewer bots or a lower render scale.
- **Laptops:** plug in the charger. Some systems throttle the GPU on battery.

**Expected result:** **Show FPS in match** reports a steady rate close to your display's refresh rate.

## Mouse, keyboard and controller

| Symptom | Fix |
| --- | --- |
| The camera does not turn with the mouse | Make sure the game window has focus. If the pause menu is open, select **RESUME**. |
| Aiming feels too fast or slow only while aiming down sights | Adjust **Mouse ADS** or **Mouse Scope** in **SETTINGS → CONTROLS** |
| A key does nothing | Check **SETTINGS → CONTROLS** for a changed binding. **Reset controls → Restore defaults** brings back the defaults. |
| Team Ping does nothing | Older profiles may keep a custom T or R3 binding. Assign a free input under **Equipment**. |
| Controller not detected | Reconnect it. If **SETTINGS** still does not show **CONTROLLER DETECTED**, quit and relaunch with the controller connected. |
| The stick drifts | Raise **Stick Deadzone** in **SETTINGS** |
| You cannot reach a menu option with the D-pad | Press right on rows with two selectors, such as Mode and Preset |

## Playing online

See [When a friend cannot join](../PLAYING_MULTIPLAYER.md#when-a-friend-cannot-join) for step-by-step fixes. The most common causes:

- **Different versions.** Everyone must run the same version. Check the badge on the main menu.
- **The host's router does not forward UDP port 7777.** The lobby shows **NAT: LAN ONLY (UPnP UNAVAILABLE)**. Use a shared private network such as Tailscale, or a dedicated server.
- **An expired or mistyped code.** Codes look like `S7-4829`. Ask the host to read the current code from the lobby.

## Audio

- **No sound:** check **Master Volume** in **SETTINGS** and the **Ambience**, **Feedback** and **UI** levels in **AUDIO & COMFORT**. Use **Sample** to test each one.
- **Footsteps are hard to hear:** lower **Ambience**. Headphones make direction easier to judge.

## Start fresh

To reset all settings, saved kits and career totals, quit the game and move `profile.cfg` out of the [user data folder](install.md#where-your-settings-live). The game creates a new profile on the next launch. Move the file back to restore your old profile.

## Report a problem

[Open an issue](https://github.com/Kodade/biomech-war/issues) and include:

- your operating system and computer or GPU;
- the version on the main menu;
- the arena, mode and number of bots or players;
- what you expected and what happened;
- for online problems, whether you were host or guest and the **NAT** status the host saw.
