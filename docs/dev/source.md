# Run from source

Players do not need this page. [Install the desktop release](../guide/install.md) instead.

## Run in the Godot editor

1. Install the [standard Godot 4.7.2 editor](https://github.com/godotengine/godot/releases/tag/4.7.2-stable), the version the desktop builds are tested with.
2. Run `git clone https://github.com/Kodade/biomech-war.git`.
3. Open Godot, import `biomech-war/project.godot` and press **F5**.

**Expected result:** the main menu opens with the version badge from `scripts/game_config.gd`.

## Run the checks

With Godot 4.7.2, Node.js, Python 3 and GNU `timeout` available, run `bash tests/run_all.sh` from the repository. Set `GODOT` to the editor's absolute path if it is not on your `PATH`. CI runs the same script. See [Rehearse locally](../PLAYING_MULTIPLAYER.md#rehearse-locally) for individual network scenarios.

## Preview these docs

```bash
uvx --with mkdocs-material mkdocs serve
```

Then open `http://127.0.0.1:8000`. To publish them, see [Publishing the website and docs](PUBLISHING.md).

## Feature notes

Working notes for the first-person realism series (v0.6.0–v0.9.1) are kept with the source in [`docs/features/realism`](https://github.com/Kodade/biomech-war/tree/main/docs/features/realism). They record plans, evidence and open questions. They are not published on this site.
