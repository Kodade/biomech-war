"""Run after Godot import. All directory requests stay on loopback."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import socket
import subprocess
import tempfile
import threading
import time


class Directory(BaseHTTPRequestHandler):
    lookups = 0
    deletes = []
    heartbeats = []

    def reply(self, status, **data):
        self.send_response(status)
        self.send_header("Content-Length", str(len(json.dumps(data))))
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path.endswith("/heartbeat"):
            self.heartbeats.append((self.path, body["map_id"]))
            self.reply(200)
            return
        old = self.path != "/new/rooms"
        time.sleep(0.65 if old else 1.05)
        if self.path == "/error/rooms":
            self.reply(503, error="obsolete")
            return
        self.reply(201, code="S7-1111" if old else "S7-2222", address="127.0.0.1",
                   port=body["port"], host_token="old" if old else "new")

    def do_DELETE(self):
        self.deletes.append((self.path, self.headers.get("Authorization")))
        self.reply(200)

    def do_GET(self):
        if self.path in ("/old/rooms", "/new/rooms"):
            old = self.path == "/old/rooms"
            time.sleep(0.35 if old else 0.05)
            self.reply(200, rooms=[{"code": "S7-1111" if old else "S7-2222"}])
            return
        if self.path == "/rooms/S7-5555":
            self.reply(200, code="S7-5555", address="127.0.0.1", port=port)
            return
        Directory.lookups += 1
        if Directory.lookups == 1:
            time.sleep(0.2)
            self.reply(200, code="S7-1234", address="127.0.0.1", port=port)
        else:
            time.sleep(0.4)
            self.reply(404)


with tempfile.TemporaryDirectory() as home, ThreadingHTTPServer(("127.0.0.1", 0), Directory) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with socket.socket(type=socket.SOCK_DGRAM) as udp, socket.socket(type=socket.SOCK_DGRAM) as second:
        udp.bind(("127.0.0.1", 0))
        second.bind(("127.0.0.1", 0))
        port = udp.getsockname()[1]
        other_port = second.getsockname()[1]
    run = subprocess.run(
        [os.environ.get("GODOT", "godot"), "--headless", "--path", str(Path(__file__).resolve().parents[1]),
         "res://tests/admission_test.tscn", "--", str(server.server_port), str(port), str(other_port)],
        env=dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, XDG_DATA_HOME=home), timeout=45,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(run.stdout)
    server.shutdown()
    assert ("/old/rooms/S7-1111", "Bearer old") in Directory.deletes, Directory.deletes
    assert Directory.deletes.count(("/new/rooms/S7-2222", "Bearer new")) == 2
    assert Directory.heartbeats == [("/new/rooms/S7-2222/heartbeat", "foundry_09")] * 2, Directory.heartbeats
    assert run.returncode == 0 and "ADMISSION COMPLETE" in run.stdout
    assert not any(marker in run.stdout for marker in ("ERROR", "FAIL", "WARNING"))
