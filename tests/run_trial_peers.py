"""Run a headless ENet scenario after Godot import. Each peer owns its profile."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CLIENTS = {"round_presets": 1, "signal_theft": 2, "yard_duel": 1, "yard_teams": 3}
ERROR = re.compile(r"ERROR:|SCRIPT ERROR|Parse Error|^FAIL|Timed out", re.MULTILINE)


def run(scenario, prior_map="foundry_09"):
    with tempfile.TemporaryDirectory() as directory, ExitStack() as stack:
        peers = {}

        def launch(name, port):
            home = Path(directory) / name
            home.mkdir()
            path = home / "peer.log"
            log = stack.enter_context(path.open("wb"))
            env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                       XDG_DATA_HOME=str(home / "data"), XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"))
            script = "private_yard" if scenario.startswith("yard_") else scenario
            command = [os.environ.get("GODOT", "godot"), "--headless", "--max-fps", "60",
                       "--path", str(ROOT), "-s", f"res://tests/test_{script}.gd",
                       "--", "host" if name == "host" else "client", str(port)]
            if script == "private_yard":
                command.extend([str(CLIENTS[scenario] + 1), directory, prior_map])
            process = subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT)
            peers[name] = (process, path)
            return process, path

        # Port zero lets ENet reserve a free port before clients are launched.
        host, host_log = launch("host", 0)
        deadline = time.monotonic() + 75
        timed_out = False
        try:
            while host.poll() is None and time.monotonic() < deadline:
                ready = re.search(r"^PORT (\d+)$", host_log.read_text(), re.MULTILINE)
                if ready:
                    for index in range(CLIENTS[scenario]):
                        launch(f"client-{index + 1}", ready[1])
                    break
                time.sleep(0.05)
            for process, _ in peers.values():
                process.wait(timeout=max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            timed_out = True
            print(f"{scenario} timed out")
        finally:
            for process, _ in peers.values():
                if process.poll() is None:
                    process.kill()
                process.wait()

        passed = not timed_out and len(peers) == CLIENTS[scenario] + 1
        for name, (process, path) in peers.items():
            output = path.read_text()
            ok = process.returncode == 0 and "RESULT: PASS" in output and not ERROR.search(output)
            print(f"{scenario} {name} rc={process.returncode}\n{output}")
            passed = passed and ok
        return passed


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scenario", choices=CLIENTS)
    parser.add_argument("--prior-map", default="foundry_09", help="Arena selected before Switchyard")
    args = parser.parse_args()
    raise SystemExit(0 if run(args.scenario, args.prior_map) else 1)
