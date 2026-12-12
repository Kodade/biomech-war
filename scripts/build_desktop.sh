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

Note: On non-macOS machines, exporting a macOS .dmg may require exporting as
a .zip or building the macOS target on a Mac.
-------------------------------------------------------------------------------
EOF
}

export_target() {
  local platform="$1"
  local preset_name=""
  local out_dir=""
  local out_file=""

  case "${platform}" in
    macos)
      preset_name="macOS"
      out_dir="${REPO_ROOT}/builds/macos"
      out_file="${out_dir}/BioMechWar.dmg"
      ;;
    windows)
      preset_name="Windows Desktop"
      out_dir="${REPO_ROOT}/builds/windows"
      out_file="${out_dir}/BioMechWar.exe"
      ;;
    linux)
      preset_name="Linux"
      out_dir="${REPO_ROOT}/builds/linux"
      out_file="${out_dir}/BioMechWar.x86_64"
      ;;
    *)
      echo "Error: Unknown target '${platform}'." >&2
      usage >&2
      exit 1
      ;;
  esac

  mkdir -p "${out_dir}"
  echo "==> Exporting '${preset_name}' -> ${out_file}"

  if ! "${GODOT}" --headless --path "${REPO_ROOT}" --export-release "${preset_name}" "${out_file}"; then
    print_template_help
    exit 1
  fi

  echo "    Done: ${out_file}"
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------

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

Install Godot 4.3+ (https://godotengine.org/download) or run with:
  GODOT_BIN=/path/to/godot ./scripts/build_desktop.sh
EOF
  exit 1
fi

echo "Using Godot binary: ${GODOT}"
"${GODOT}" --version || true

if [[ "${TARGET}" == "all" ]]; then
  export_target macos
  export_target windows
  export_target linux
else
  export_target "${TARGET}"
fi

echo ""
echo "All requested desktop exports completed! Check ${REPO_ROOT}/builds/"
