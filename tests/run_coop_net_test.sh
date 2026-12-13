#!/usr/bin/env bash
# Headless 2-peer ENet Co-op verification (v0.2.1). Usage:
#   GODOT=/path/to/Godot tests/run_coop_net_test.sh
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-24611}"
OUT="$(mktemp -d)"

"$GODOT" --headless --path . res://tests/coop_net_test.tscn -- --role=host --port="$PORT" >"$OUT/host.log" 2>&1 &
HOST_PID=$!
sleep 1
"$GODOT" --headless --path . res://tests/coop_net_test.tscn -- --role=client --port="$PORT" >"$OUT/client.log" 2>&1 &
CLIENT_PID=$!

wait "$CLIENT_PID"; CLIENT_RC=$?
wait "$HOST_PID"; HOST_RC=$?

# Offline regression run (solo Co-op paths).
"$GODOT" --headless --path . res://tests/coop_net_test.tscn -- --role=solo >"$OUT/solo.log" 2>&1
SOLO_RC=$?

status=0
for who in host client solo; do
  log="$OUT/$who.log"
  echo "===== $who ====="
  grep -E "^\[(HOST|CLIENT|SOLO)\]" "$log"
  # The client's spoofed authority-only RPCs MUST be rejected by the host with this error.
  if [ "$who" = host ]; then
    if grep -q "RPC '_rpc_apply_kill' is not allowed" "$log"; then
      echo "CHECK host_rejected_spoofed_rpc PASS"
    else
      echo "CHECK host_rejected_spoofed_rpc FAIL"; status=1
    fi
  fi
  # Ignored: the expected spoof rejections above (only _rpc_apply_kill / _rpc_end_coop_match;
  # Godot <=4.6 prints 'Mode is 2', 4.7+ prints 'Mode is "authority"'), and the headless dummy renderer's
  # 'Parameter "m" is null' (mesh_get_surface_count) noise, which is unrelated to networking.
  errors="$(grep -E "ERROR|Node not found" "$log" \
    | grep -Ev "RPC '_rpc_(apply_kill|end_coop_match)' is not allowed on node /root/MatchManager from: [0-9]+\. Mode is (2|\"authority\"), authority is 1\." \
    | grep -v 'Parameter "m" is null' )"
  nnf="$(grep -c "Node not found" "$log")"
  echo "Node not found errors: $nnf"
  if [ -n "$errors" ]; then
    echo "Unexpected errors:"; echo "$errors" | head -20; status=1
  fi
  grep -q "CHECK .* FAIL" "$log" && status=1
done
echo "host rc=$HOST_RC client rc=$CLIENT_RC solo rc=$SOLO_RC logs=$OUT"
if [ "$HOST_RC" -ne 0 ] || [ "$CLIENT_RC" -ne 0 ] || [ "$SOLO_RC" -ne 0 ]; then status=1; fi
if [ "$status" -eq 0 ]; then echo "COOP NET TEST: PASS"; else echo "COOP NET TEST: FAIL"; fi
exit "$status"
