#!/usr/bin/env bash
# One-command launcher for BioMech War (skips the Godot Editor and jumps straight into the game).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if command -v godot >/dev/null 2>&1; then
  GODOT_BIN="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  GODOT_BIN="$(command -v godot4)"
elif [ -x "$HOME/.local/bin/godot" ]; then
  GODOT_BIN="$HOME/.local/bin/godot"
else
  echo "Godot 4 was not found in PATH or ~/.local/bin/godot."
  echo "Install Godot 4 from https://godotengine.org/download and try again."
  exit 1
fi

exec "$GODOT_BIN" --path "$SCRIPT_DIR" "$@"
