# Graphics, audio and comfort

Open **SETTINGS** from the main menu. In a match, **Esc** or **Start** also shows the live graphics options. Every setting here is local to your computer and does not affect other players.

## Basic settings

| Setting | Notes |
| --- | --- |
| **Mouse Sensitivity** | Hip-fire turn speed |
| **Master Volume** | Overall volume |
| **Field of View** | Wider shows more of the arena, narrower makes targets larger. Default 78°. |
| **Fullscreen** | Off by default. The game starts in a 1280 × 720 window. |
| **Bodycam Filter** | The bodycam look: grain, color fringing and vignette. Turn it off for a clean image. |
| **Gamepad Sensitivity**, **Stick Deadzone**, **Invert Look Y** | Controller look settings. Invert also applies to the mouse. |

**CONTROLS** opens bindings and aim speeds. See [Controls](controls.md).

## Graphics

Select **GRAPHICS**.

| Option | Choices |
| --- | --- |
| **Preset** | **Performance** (50% scale, 2× MSAA), **Balanced** (67%, 2×), **Quality** (100%, 4×). **Custom** appears when you change the values yourself. |
| **3D Render Scale** | 40–100%. Lower renders the 3D world at fewer pixels for a higher frame rate. The HUD and menus stay sharp. The resulting resolution is shown below the slider. |
| **Anti-aliasing** | Off, 2× MSAA or 4× MSAA |
| **Camera Shake** | 0–100%. Sprint sway, landing and impact motion. Set it to 0 for a steady camera. Aim and recoil are unchanged. |
| **Show FPS in match** | Adds a frame-rate counter |

New profiles on a Retina Mac start at 40% and 2× MSAA. Fullscreen on those screens has far more pixels than the menu window. Everyone else starts at 100% and 4×.

### Finding a good setting

1. Start with **Balanced**.
2. Turn on **Show FPS in match** and play a Skirmish on Foundry 09 or Sector 7.
3. If the counter often drops below your display's refresh rate, lower **3D Render Scale** in steps of about 10%.
4. If edges look jagged and you have frame rate to spare, raise **Anti-aliasing**.

On an M2 MacBook Air, the project's own tests held about 60 FPS with five bots at 40% and 2× MSAA. Dense smoke with many bots can still drop lower.

### Bodycam, shadows and performance

Select **Bodycam, shadows & performance** in Graphics for:

- **Bodycam grain**, **Color fringing** and **Vignette**, each 0–100%;
- **Foundry bath shadows**, the shadows from the molten baths in Foundry 09;
- **Run Foundry performance test**, an experimental offline test that compares floor and bridge views with shadows on and off. It changes nothing unless you choose **Apply recommendation**. The result describes those two views only.

## Audio and comfort

Select **AUDIO & COMFORT**.

- **Ambience**, **Feedback** and **UI** have their own levels. **Sample** plays an example of each.
- **Reticle** cycles through Ice, Mint, Amber and Pink. **Bold** thickens it. A preview shows the result.
- **Larger HUD & prompts** enlarges HUD text and on-screen prompts.
- **Dark flashbang** turns the flash to black instead of white. It lasts as long and hides as much.

### Motion comfort

If camera motion bothers you:

- set **Camera Shake** to 0;
- turn off **Bodycam Filter**, or lower grain, fringing and vignette;
- widen **Field of View**;
- use **Dark flashbang** if bright flashes are uncomfortable.

Reports of discomfort help. [Open an issue](https://github.com/Kodade/biomech-war/issues) with your settings and what you noticed.

## Previous presentation

To play one session with the look from before v0.6.0, launch with `-- --legacy-presentation`. See [Restore the previous look](install.md#restore-the-previous-look).
