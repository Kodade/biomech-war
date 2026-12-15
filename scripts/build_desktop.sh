#!/usr/bin/env bash
# =============================================================================
# BioMech War — One-Command Desktop Export Script
#
# Usage:
#   ./scripts/build_desktop.sh [macos|windows|linux|all]
#
# Defaults to "all" if no target is specified.
# Set GODOT_BIN=/path/to/godot to override auto-detection.
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

usage() {
  echo "Usage: $0 [macos|windows|linux|all]"
  echo ""
  echo "Exports standalone release builds of BioMech War into builds/<platform>/."
  echo "Defaults to 'all' if no platform argument is provided."
}

find_godot() {
  if [[ -n "${GODOT_BIN:-}" ]]; then
    if [[ -x "${GODOT_BIN}" ]]; then
      echo "${GODOT_BIN}"
      return 0
    fi
    echo "Error: GODOT_BIN is set to '${GODOT_BIN}', but it is not executable." >&2
    return 1
  fi

  local candidates=(
    "godot"
    "godot4"
    "${HOME}/.local/bin/godot"
    "/Applications/Godot.app/Contents/MacOS/Godot"
  )

  for candidate in "${candidates[@]}"; do
    if command -v "${candidate}" >/dev/null 2>&1; then
      command -v "${candidate}"
      return 0
    elif [[ -x "${candidate}" ]]; then
      echo "${candidate}"
      return 0
    fi
  done

  return 1
}

print_template_help() {
  cat >&2 <<'EOF'

-------------------------------------------------------------------------------
Export failed! If Godot reported missing export templates, install them once:

  1. Open this project in the Godot 4 Editor.
  2. Click: Editor -> Manage Export Templates -> Download and Install
  3. Wait for the download to finish, then re-run this script.

The macOS ZIP is input for signing only. Never attach it to a release.
-------------------------------------------------------------------------------
EOF
}

run_godot() {
  local log="$stage/godot.log"
  if ! "$GODOT" --headless --path "$REPO_ROOT" "$@" 2>&1 | tee "$log" ||
      grep -Fq "ERROR:" "$log"; then
    print_template_help
    exit 1
  fi
}

copy_notices() {
  mkdir -p "$1/LICENSES"
  cp LICENSE THIRD_PARTY_LICENSES.md assets/fonts/OFL-*.txt licenses/Godot-{LICENSE,COPYRIGHT}.txt "$1/LICENSES/"
  echo "BioMech War source: https://github.com/Kodade/biomech-war/tree/$source_sha" > "$1/LICENSES/SOURCE.txt"
}

export_target() {
  local dir="$stage/$1" output="$REPO_ROOT/builds/$1"
  mkdir -p "$dir" "$output"
  case "$1" in
    macos)
      # The exported template signature is stale. Only distribute the signed DMG.
      run_godot --export-release macOS "$stage/export.zip"
      unzip -q "$stage/export.zip" -d "$dir"
      local apps=("$dir"/*.app)
      [[ ${#apps[@]} == 1 && -d "${apps[0]}/Contents/Resources" ]] || exit 1
      copy_notices "${apps[0]}/Contents/Resources"
      (cd "$dir" && zip -qry "$stage/BioMechWar-macOS.zip" .)
      mv "$stage/BioMechWar-macOS.zip" "$output/"
      ;;
    windows)
      run_godot --export-release "Windows Desktop" "$dir/BioMechWar.exe"
      test -s "$dir/BioMechWar.exe"
      copy_notices "$dir"
      (cd "$dir" && zip -qr "$stage/BioMechWar-Windows.zip" .)
      mv "$stage/BioMechWar-Windows.zip" "$output/"
      cp -R "$dir/." "$output/"
      ;;
    linux)
      run_godot --export-release Linux "$dir/BioMechWar.x86_64"
      test -s "$dir/BioMechWar.x86_64"
      chmod +x "$dir/BioMechWar.x86_64"
      copy_notices "$dir"
      tar -czf "$output/BioMechWar-Linux.tar.gz" -C "$dir" .
      cp -R "$dir/." "$output/"
      ;;
  esac
}

TARGET="${1:-all}"

if [[ "${TARGET}" == "-h" || "${TARGET}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ "${TARGET}" != "macos" && "${TARGET}" != "windows" && "${TARGET}" != "linux" && "${TARGET}" != "all" ]]; then
  echo "Error: Invalid argument '${TARGET}'." >&2
  usage >&2
  exit 1
fi

if ! GODOT="$(find_godot)"; then
  cat >&2 <<'EOF'
Error: Could not find Godot 4 binary!

Checked:
  - godot (in PATH)
  - godot4 (in PATH)
  - ~/.local/bin/godot
  - /Applications/Godot.app/Contents/MacOS/Godot

Install Godot 4.7.2 (https://godotengine.org/download) or run with:
  GODOT_BIN=/path/to/godot ./scripts/build_desktop.sh
EOF
  exit 1
fi

echo "Using Godot binary: ${GODOT}"
cd "$REPO_ROOT"
version="$("$GODOT" --version)"
[[ "$version" == 4.7.2.stable* ]] || { echo "Expected Godot 4.7.2 stable, got $version" >&2; exit 1; }
source_sha="$(git rev-parse HEAD)"
mkdir -p builds
stage="$(mktemp -d "$REPO_ROOT/builds/.export.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
run_godot --import

if [[ "${TARGET}" == "all" ]]; then
  export_target macos
  export_target windows
  export_target linux
else
  export_target "${TARGET}"
fi

echo ""
echo "All requested desktop exports completed! Check ${REPO_ROOT}/builds/"
