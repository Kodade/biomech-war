#!/usr/bin/env bash
# BioMech War — unified regression runner.
#
# Runs every automated check in one go and exits 0 only if ALL of them pass:
#   - relay server self-test + JS / shell syntax checks
#   - Godot asset import (also catches scripts that fail to parse)
#   - headless GDScript regression tests (tests/test_*.gd)
#   - local ENet matches, room admission, rematches, dedicated servers and packet loss
# Requires Node.js, Python 3 and Godot 4.7.2.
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
# Keep tests out of a player's profile, including the macOS application support directory.
export HOME="$LOG_DIR/home" CFFIXED_USER_HOME="$LOG_DIR/home"
export XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
mkdir -p "$HOME"
PASSED=()
FAILED=()

# Godot can log errors and still exit successfully, especially in deferred calls.
GODOT_ERROR_RE='ERROR:|SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Cannot call method'

# The network runner prints a summary and filters some engine errors. Inspect
# the raw logs too, exempting only the host's two deliberate spoof rejections.
check_peer_logs() {
  local out
  out="$(sed -n 's/^host rc=.* logs=//p' "$1")"
  local expected="^ERROR: RPC '_rpc_(apply_kill|end_coop_match)' is not allowed on node /root/MatchManager from: [0-9]+\. Mode is (2|\"authority\"), authority is 1\.$"
  local peer
  for peer in host client solo; do
    if [ ! -r "$out/$peer.log" ]; then
      echo "Missing $peer log"
    elif [ "$peer" = host ]; then
      grep -E "$GODOT_ERROR_RE" "$out/$peer.log" | grep -Ev "$expected"
    else
      grep -E "$GODOT_ERROR_RE" "$out/$peer.log"
    fi
  done
}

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
  if [ "$name" = run_coop_net_test.sh ]; then
    errs="$(check_peer_logs "$log" | head -20)"
  elif [ "${CHECK_GODOT_ERRORS:-0}" = 1 ]; then
    errs="$(grep -E "$GODOT_ERROR_RE" "$log" | head -20)"
  fi
  if [ "$name" = test_beveled_box.gd ] && ! grep -qx 'Beveled box failures = 0' "$log"; then
    errs="$errs Missing beveled box result"
  fi
  if [[ "$name" == "Rendered spread "* ]] && ! grep -qx 'PASS rendered spread' "$log"; then
    errs="$errs Missing rendered spread result"
  fi
  if [[ "$name" == spread-* ]] && ! grep -qx 'PASS headless spread' "$log"; then
    errs="$errs Missing headless spread result"
  fi
  if [[ "$name" == cases-rendered-* ]]; then
    grep -qx 'PASS rendered cases' "$log" || errs="$errs Missing rendered case result"
  elif [[ "$name" == cases-* ]]; then
    grep -qx 'PASS headless cases' "$log" || errs="$errs Missing headless case result"
  fi
  if [ "$rc" -eq 0 ] && [ -z "$errs" ]; then
    echo "--> PASS: $name"
    PASSED+=("$name")
  else
    [ -n "$errs" ] && { echo "Godot errors:"; echo "$errs"; }
    echo "--> FAIL: $name (rc=$rc, log: $log)"
    FAILED+=("$name")
  fi
}

# --- Node & shell checks -------------------------------------------------------------
run_step "relay-server self-test"        "$NODE" relay-server/server.js --self-test
run_step "Node and Worker relay contract" "$NODE" relay-server/test_contract.js
run_step "node --check relay-server/worker.js" "$NODE" --check relay-server/worker.js
run_step "node --check web/app.js"       "$NODE" --check web/app.js
run_step "bash -n play.sh"               bash -n play.sh
run_step "desktop smoke checks" python3 -B tools/desktop/test_smoke.py
run_step "performance checks" python3 -B tools/realism/performance/test_replay.py

# --- Godot -----------------------------------------------------------------------------
# Import first so a fresh clone (or CI runner) has .godot/ caches and class UIDs ready.
CHECK_GODOT_ERRORS=1 run_step "godot --import" "$GODOT" --headless --path . --import --quit
run_step "realism rollback" env GODOT="$GODOT" python3 tests/run_realism_rollback.py

run_godot_test() {
  local name="$1" script="$2"
  shift 2
  # Settings, arena choices and records must not carry over to another test.
  mkdir -p "$LOG_DIR/${name}"
  CHECK_GODOT_ERRORS=1 run_step "${name}.gd" env HOME="$LOG_DIR/${name}" CFFIXED_USER_HOME="$LOG_DIR/${name}" \
    XDG_DATA_HOME="$LOG_DIR/${name}/data" XDG_CONFIG_HOME="$LOG_DIR/${name}/config" XDG_CACHE_HOME="$LOG_DIR/${name}/cache" timeout 300 "$GODOT" --headless --path . -s "res://tests/$script.gd" "$@"
}

for t in test_assets_and_audio test_soundscape test_character_motion test_combat_authority test_v042_p1_combat_ai test_v043_p2_polish test_hit_regions test_bot_targeting test_v022_player_feel test_menu_and_arenas \
  test_solo_skirmish test_sector7_practice test_first_deployment test_match_results test_controls_and_dedicated \
  test_controls_custom test_comfort test_graphics_tuning test_weapon_readability test_beveled_box test_deployment_options test_settings_integration \
  test_round_presets test_round_compatibility test_field_trials test_switchyard_12 test_splicer test_signal_theft \
  test_field_kit_trials test_last_signal test_local_challenge \
  test_resistance_rig test_infiltrator_arms test_sleeve_framing test_weapon_overrides \
  test_realism_grips test_carbines test_pump test_power_kit test_power_launch test_power_cover test_throwables test_rifle_asset test_rifle_pair test_rifle_motion test_realism_stride test_vault_light test_rifle_runtime; do
  run_godot_test "$t" "$t"
done
run_godot_test test_realism_world test_realism_world
run_godot_test test_realism_world_legacy test_realism_world -- --legacy-presentation
run_godot_test test_realism_world_study test_realism_world -- --rifle-study
run_godot_test test_infiltrator_motion test_rifle_motion -- --infiltrator
run_godot_test test_infiltrator_runtime test_rifle_runtime -- --infiltrator
run_godot_test test_infiltrator_invalid test_rifle_runtime -- --infiltrator --invalid-arms --expect-fallback
run_godot_test test_infiltrator_legacy test_rifle_runtime -- --infiltrator --legacy-presentation
run_godot_test test_weapon_overrides_legacy test_weapon_overrides -- --legacy-presentation
run_godot_test test_grips_legacy test_realism_grips -- --realism --legacy-presentation
run_godot_test test_grips_missing test_realism_grips -- --missing-arms
run_godot_test test_carbines_legacy test_carbines -- --legacy-presentation
run_godot_test test_carbines_missing test_carbines -- --missing-arms
run_godot_test test_carbines_invalid test_carbines -- --invalid-r6
for script in test_pump test_power_kit test_throwables; do
  run_godot_test "${script}_legacy" "$script" -- --legacy-presentation
  run_godot_test "${script}_missing" "$script" -- --missing-arms
done
run_godot_test test_power_launch_legacy test_power_launch -- --legacy-presentation
run_godot_test test_rifle_invalid test_rifle_runtime -- --invalid-rifle --expect-fallback
run_godot_test test_rifle_legacy test_rifle_runtime -- --legacy-presentation
run_godot_test test_rifle_study test_rifle_runtime -- --rifle-study --expect-study
run_godot_test test_rifle_study_explicit test_rifle_runtime -- --rifle-study --realism
run_godot_test test_rifle_study_rollback test_rifle_runtime -- --legacy-presentation --rifle-study --realism
run_godot_test test_rifle_rollback test_rifle_runtime -- --realism --legacy-presentation
run_godot_test test_rifle_runtime_enabled test_rifle_runtime -- --realism
run_godot_test test_rifle_performance test_rifle_performance -- --realism
run_godot_test test_realism_stride_legacy test_realism_stride -- --legacy-presentation

# Compare fresh processes so resource caches and RNG state cannot cross runs.
for mode in realism legacy-presentation; do
  ARENA_OUT="$LOG_DIR/arena-$mode" run_godot_test "arena-$mode" test_realism_arenas -- "--$mode"
  run_godot_test "impacts-$mode" test_realism_impacts -- "--$mode"
  run_godot_test "cases-$mode" test_realism_cases -- "--$mode"
  if [ "${RENDERED_TESTS:-0}" = 1 ]; then
    profile="$LOG_DIR/rendered-cases-$mode"
    mkdir -p "$profile"
    CHECK_GODOT_ERRORS=1 run_step "cases-rendered-$mode" env HOME="$profile" CFFIXED_USER_HOME="$profile" \
      XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
      timeout 40 "$GODOT" --windowed --resolution 640x360 --audio-driver Dummy --fixed-fps 60 \
      -s tests/test_realism_cases.gd -- --rendered-cases "--$mode"
  fi
done
for map in sector7_ruins foundry_09 deadlock_bridge switchyard_12; do
  run_step "Arena parity $map" cmp "$LOG_DIR/arena-realism/$map.txt" "$LOG_DIR/arena-legacy-presentation/$map.txt"
done

for mode in default legacy-presentation invalid-rifle; do
  for effects in dry wet; do
    run_godot_test "spread-$mode-$effects" test_rendered_spread -- --headless-spread "--$mode" "--$effects"
    if [ "${RENDERED_TESTS:-0}" = 1 ]; then
      profile="$LOG_DIR/rendered-$mode-$effects"
      mkdir -p "$profile"
      CHECK_GODOT_ERRORS=1 run_step "Rendered spread $mode $effects" env HOME="$profile" CFFIXED_USER_HOME="$profile" \
        XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
        timeout 40 "$GODOT" --windowed --resolution 640x360 --audio-driver Dummy --fixed-fps 60 \
        -s tests/test_rendered_spread.gd -- "--$mode" "--$effects"
    fi
  done
done
if [ "${RENDERED_TESTS:-0}" = 1 ]; then
  for script in tests/test_power_cover tests/test_throwables tests/test_switch_resources tools/realism/smoke/test_cover; do
    name="${script##*/}"
    profile="$LOG_DIR/rendered-$name"
    mkdir -p "$profile"
    CHECK_GODOT_ERRORS=1 run_step "Rendered $name" env HOME="$profile" CFFIXED_USER_HOME="$profile" \
      XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
      OUT="$profile" timeout 150 "$GODOT" --windowed --resolution 1280x720 --audio-driver Dummy \
      --fixed-fps 60 -s "$script.gd" -- --realism --clearance
  done
fi

run_step "run_coop_net_test.sh" env GODOT="$GODOT" timeout 300 bash tests/run_coop_net_test.sh

run_step "ENet round presets" env GODOT="$GODOT" python3 tests/run_trial_peers.py round_presets
run_step "ENet Signal Theft" env GODOT="$GODOT" python3 tests/run_trial_peers.py signal_theft
run_step "ENet Switchyard duel" env GODOT="$GODOT" python3 tests/run_trial_peers.py yard_duel
run_step "ENet Switchyard 2v2" env GODOT="$GODOT" python3 tests/run_trial_peers.py yard_teams

run_step "Room admission and directory retries" env GODOT="$GODOT" timeout 60 python3 tests/run_admission_test.py
run_step "Lobby and dedicated rematches" env GODOT="$GODOT" timeout 150 "$NODE" tests/playtest_lobby.js
run_step "Host rotation and votes" env GODOT="$GODOT" timeout 150 "$NODE" tests/playtest_lobby.js --rotation
run_step "Network impairment matrix" env GODOT="$GODOT" timeout 450 python3 tests/run_network_matrix.py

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
