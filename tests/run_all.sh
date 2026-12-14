#!/usr/bin/env bash
# BioMech War — unified regression runner (v0.2.3).
#
# Runs every automated check in one go and exits 0 only if ALL of them pass:
#   - relay server self-test + JS / shell syntax checks
#   - Godot asset import (also catches scripts that fail to parse)
#   - headless GDScript regression tests (tests/test_*.gd)
#   - the 2-peer ENet Co-op network test (tests/run_coop_net_test.sh)
#
# Usage (from anywhere):
#   bash tests/run_all.sh
#   GODOT=/path/to/Godot bash tests/run_all.sh   # if `godot` is not on your PATH
#   NODE=/path/to/node   bash tests/run_all.sh
set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
NODE="${NODE:-node}"
LOG_DIR="$(mktemp -d)"
PASSED=()
FAILED=()

# Lines that mean a GDScript test broke even if it still exited 0 (e.g. a script error
# inside a deferred call). Generic engine "ERROR:" lines are not matched, so headless
# dummy-renderer noise (e.g. 'Parameter "m" is null') does not fail the run.
SCRIPT_ERROR_RE='SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Cannot call method'

# run_step <name> <command...>: run a command, keep its log, record PASS/FAIL.
run_step() {
  local name="$1"; shift
  local log="$LOG_DIR/$(echo "$name" | tr -c 'A-Za-z0-9_.-' '_').log"
  echo
  echo "===== $name ====="
  "$@" >"$log" 2>&1
  local rc=$?
  tail -n 40 "$log"
  local errs=""
  if [ "${CHECK_SCRIPT_ERRORS:-0}" = 1 ]; then
    errs="$(grep -E "$SCRIPT_ERROR_RE" "$log" | head -20)"
  fi
  if [ "$rc" -eq 0 ] && [ -z "$errs" ]; then
    echo "--> PASS: $name"
    PASSED+=("$name")
  else
    [ -n "$errs" ] && { echo "Script errors:"; echo "$errs"; }
    echo "--> FAIL: $name (rc=$rc, log: $log)"
    FAILED+=("$name")
  fi
}

# --- Node & shell checks -------------------------------------------------------------
run_step "relay-server self-test"        "$NODE" relay-server/server.js --self-test
run_step "node --check relay-server/worker.js" "$NODE" --check relay-server/worker.js
run_step "node --check web/app.js"       "$NODE" --check web/app.js
run_step "bash -n play.sh"               bash -n play.sh

# --- Godot -----------------------------------------------------------------------------
# Import first so a fresh clone (or CI runner) has .godot/ caches and class UIDs ready.
CHECK_SCRIPT_ERRORS=1 run_step "godot --import" "$GODOT" --headless --path . --import --quit

for t in test_combat_authority test_hit_regions test_bot_targeting test_v022_player_feel test_menu_and_arenas test_match_results test_controls_and_dedicated; do
  CHECK_SCRIPT_ERRORS=1 run_step "$t.gd" timeout 300 "$GODOT" --headless --path . -s "res://tests/$t.gd"
done

run_step "run_coop_net_test.sh" env GODOT="$GODOT" timeout 300 bash tests/run_coop_net_test.sh

# --- Summary -----------------------------------------------------------------------------
echo
echo "================ SUMMARY ================"
for n in "${PASSED[@]}"; do echo "PASS  $n"; done
for n in "${FAILED[@]+"${FAILED[@]}"}"; do echo "FAIL  $n"; done
echo "${#PASSED[@]} passed, ${#FAILED[@]} failed (logs: $LOG_DIR)"
if [ "${#FAILED[@]}" -eq 0 ]; then
  echo "ALL TESTS: PASS"
  exit 0
fi
echo "ALL TESTS: FAIL"
exit 1
