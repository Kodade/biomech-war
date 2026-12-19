#!/usr/bin/env python3
"""After Godot --import, run GODOT=/path/to/godot python3 tests/run_network_matrix.py.

Use --rematch for just the three-player TDM to FFA rehearsal.
The game carries all replicated state over ENet. Files coordinate when to score,
drop a client and exit, so slower peers can load and report before teardown.
"""

import heapq
from itertools import product
import json
import os
from pathlib import Path
import re
import select
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
IP = "127.0.0.1"
ERROR = re.compile(r"ERROR:|SCRIPT ERROR|Parse Error|Failed to load|Invalid call|Cannot call method|Node not found")


class Proxy:
    """One socket translates one client. Delay both directions and lose every 13th datagram."""

    def __init__(self, sock, port):
        self.sock = sock
        self.server = (IP, port)
        self.client = None
        self.queue = []
        self.received = 0
        self.dropped = 0

    def pump(self):
        while self.queue and self.queue[0][0] <= time.monotonic():
            _, data, destination = heapq.heappop(self.queue)
            self.sock.sendto(data, destination)
        if select.select([self.sock], [], [], 0.005)[0]:
            data, source = self.sock.recvfrom(65535)
            if source != self.server and self.client is None:
                self.client = source
            if source not in (self.server, self.client):
                return
            self.received += 1
            if self.received % 13 == 0:
                self.dropped += 1
                return
            destination = self.client if source == self.server else self.server
            heapq.heappush(self.queue, (time.monotonic() + 0.025, data, destination))


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def verify(ids, reports, mode):
    # Check expected outcomes independently before comparing all replicated rows.
    require(ids["host"] == 1, ids)
    host = reports["host"]
    scores = host["scores"]
    humans = {key: row for key, row in scores.items() if key.startswith("peer:")}
    expected_ids = [f"peer:{pid}" for pid in sorted(ids.values())]
    require(len(set(expected_ids)) == 3 and set(humans) == set(expected_ids), scores)
    labels = ["OPERATOR", "OPERATOR #2", "OPERATOR #3"]
    require([humans[key][0] for key in expected_ids] == labels, scores)
    teams = {"biomech": 0, "resistance": 0}
    if mode == "coop":
        require(host["lives"] == 0 and host["wave"] == 1, host)
        require(scores["bot:WaveBot_1_1"][2:] == [0, 1], scores)
        require(scores["bot:WaveBot_1_2"][2:] == [1, 0], scores)
        winner, killer, kills, deaths = "BIOMECH SWARM", "peer:1", 1, 1
    elif mode == "tdm":
        teams["biomech"] = 35
        (killer,) = [key for key, row in humans.items() if row[1] == "biomech"]
        winner, kills, deaths = "BIOMECH", 35, 35
    else:
        (killer,) = [key for key in humans if humans[key][2] == 25]
        require(killer != "peer:1" and killer != f"peer:{ids.get('drop')}", scores)
        winner, kills, deaths = humans[killer][0], 25, 25
    require(host["winner"] == winner and host["teams"] == teams, host)
    for key, row in humans.items():
        require(row[2:] == [kills if key == killer else 0, deaths if key == "peer:1" else 0], scores)
    for role, report in reports.items():
        won = mode != "coop" and killer == f"peer:{ids[role]}"
        require(report == dict(host, won=won), f"{role}: {report} vs host: {host}")


def rehearse(folder, peers, wait):
    # Both guests share a callsign. Identify them by their original TDM sides.
    ids = {role: int(wait(role, "READYtdm ")) for role in peers}
    keys = [f"peer:{pid}" for pid in sorted(ids.values())]
    require(ids["host"] == 1 and len(set(keys)) == 3, ids)
    names = dict(zip(keys, ["OPERATOR", "OPERATOR #2", "OPERATOR #3"]))
    for mode in ("tdm", "ffa"):
        if mode == "ffa":
            for role in peers:
                require(int(wait(role, "READYffa ")) == ids[role], "changed peer ID")
        (folder / f"play{mode}").touch()
        reports = {role: json.loads(wait(role, f"RESULT{mode} ")) for role in peers}
        scores = reports["host"]["scores"]
        require(set(scores) == set(keys), scores)
        if mode == "tdm":
            rival, = [key for key in keys[1:] if scores[key][1] == "biomech"]
            ally, = [key for key in keys[1:] if key != rival]
            stats = {"peer:1": [1, 4], rival: [4, 3], ally: [2, 0]}
            teams = {"biomech": 4, "resistance": 3}
            winner, victor = "BIOMECH", rival
        else:
            stats = {"peer:1": [2, 4], rival: [1, 2], ally: [4, 1]}
            teams = {"biomech": 0, "resistance": 0}
            winner, victor = names[ally], ally
        for key, row in scores.items():
            require(row[0] == names[key] and row[2:] == stats[key], scores)
            if mode == "tdm":
                require(row[1] == ("biomech" if key == rival else "resistance"), scores)
        for role, report in reports.items():
            won = f"peer:{ids[role]}" == victor
            require(report == dict(scores=scores, teams=teams, winner=winner, won=won), report)
        (folder / f"finish{mode}").touch()
        for role in peers:
            wait(role, f"LOBBY {mode}")
        (folder / f"resume{mode}").touch()
    # Keep both clients connected until the host can no longer broadcast roster changes.
    wait("host", None)
    (folder / "host_exited").touch()


def run(folder, arena, mode, action, sock):
    peers = {}
    proxy = None
    deadline = time.monotonic() + (90 if action == "rematch" else 35)

    def launch(role, port):
        home = folder / role
        home.mkdir()
        env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                   XDG_DATA_HOME=str(home / "data"), XDG_CONFIG_HOME=str(home / "config"),
                   XDG_CACHE_HOME=str(home / "cache"))
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT),
               "res://tests/network_matrix.tscn", "--", role, str(folder), str(port), arena, mode, action]
        with (folder / f"{role}.log").open("wb") as log:
            peers[role] = subprocess.Popen(cmd, env=env, stdout=log, stderr=subprocess.STDOUT)

    def wait(role, marker):
        while True:
            code = peers[role].poll()
            log = (folder / f"{role}.log").read_text(errors="replace")
            require(not ERROR.search(log) and code in (None, 0), f"{role} failed: {log[-3000:]}")
            if marker is None and code == 0:
                return
            if marker:
                match = re.search(rf"^{marker}(.*)\n", log, re.MULTILINE)
                if match:
                    return match[1].strip()
            require(code is None and time.monotonic() < deadline,
                    f"{role} waiting for {marker or 'exit'}: {log[-1500:]}")
            if proxy:
                proxy.pump()
            else:
                time.sleep(0.01)

    try:
        launch("host", 0)
        port = int(wait("host", "PORT "))
        if action == "rematch":
            launch("guest", port)
            launch("direct", port)
            rehearse(folder, peers, wait)
        else:
            sock.bind((IP, 0))
            proxy = Proxy(sock, port)
            launch("delayed", sock.getsockname()[1])
            launch("drop" if action == "drop" else "direct", port)
            ids = {role: int(wait(role, "READY ")) for role in peers}
            survivors = [role for role in peers if role != "drop"]
            (folder / "pending").write_text(str(ids.get("drop", 0)))
            (folder / "pending").rename(folder / "play")
            if action == "drop":
                wait("drop", "DROPPED")
                for role in survivors:
                    require(int(wait(role, "REMOVED ")) == ids["drop"], "wrong peer removed")
                (folder / "continue").touch()
            reports = {role: json.loads(wait(role, "RESULT ")) for role in survivors}
            verify(ids, reports, mode)
            (folder / "finish").touch()
        for role in peers:
            wait(role, None)
        if action == "rematch":
            print("PASS three peers, Sector 7 TDM -> Foundry 09 FFA -> lobby", flush=True)
            return
        require(proxy.dropped > 0, "no packet loss exercised")
        print(f"PASS {arena} {mode} {action} 25ms each way, dropped {proxy.dropped}/{proxy.received}", flush=True)
    finally:
        for process in peers.values():
            if process.poll() is None:
                process.kill()
        for process in peers.values():
            process.wait(timeout=3)


def main():
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    arenas = ("sector7_ruins", "foundry_09", "bio_vault", "deadlock_bridge")
    cases = [(arena, mode, "drop" if (arena, mode) == ("deadlock_bridge", "ffa") else "normal")
             for arena, mode in product(arenas, ("ffa", "tdm", "coop"))]
    if "--rematch" in sys.argv:
        cases = []
    cases.append(("sector7_ruins", "tdm", "rematch"))
    for arena, mode, action in cases:
        with tempfile.TemporaryDirectory() as folder, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            try:
                run(Path(folder), arena, mode, action, sock)
            except Exception:
                for path in Path(folder).glob("*.log"):
                    print(path.name, path.read_text(errors="replace")[-3000:])
                raise


if __name__ == "__main__":
    main()
