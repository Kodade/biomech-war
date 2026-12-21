"""Run portable checks, plus replay tests when given a modern E/F/H smoke folder."""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import shutil
import struct
import sys
import tempfile
from threading import Barrier
import unittest
from unittest.mock import Mock, patch
import zlib

import guard
import run
import verify


class Replay(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.path = Path(scratch.name)
        for file in source.iterdir():
            if file.is_file():
                shutil.copy(file, self.path)
        self.trial = self.path / "trial1.json"
        self.data = json.loads(self.trial.read_text())
        self.assertIn(self.data["stage"], ("E", "F", "H"))
        self.assertTrue(self.data["realism_active"])
        output = redirect_stdout(StringIO())
        output.__enter__()
        self.addCleanup(output.__exit__, None, None, None)
        self.assertEqual(verify.verify(self.path), 0)

    def reject(self):
        self.trial.write_text(json.dumps(self.data))
        with self.assertRaises(ValueError):
            verify.verify(self.path)

    def test_non_rifle_fallback(self):
        for i in (1, 3):
            swap = self.data["events"][0]["swaps"][i]
            swap[4] = False
            self.reject()
            swap[4] = True

    def test_bad_lap(self):
        self.data["events"][1]["swaps"][0][0] = -1
        self.reject()

    def test_missing_shot(self):
        self.data["events"][-1]["shots"].pop()
        self.reject()

    def test_bad_dimensions(self):
        self.data["dimensions"][1] = "(1, 1)"
        self.reject()

    def test_terminal_throttle(self):
        path = self.path / "build.json"
        build = json.loads(path.read_text())
        build.update(mode="events", acceptance=True, model="Mac14,2",
                     flags=verify.command_flags("events", False))
        path.write_text(json.dumps(build))
        states = []
        for name in ("import", "trial1"):
            (self.path / f"{name}-rss.csv").write_text("unix_s,idle_s,rss_KiB\n1,60,100\n")
            for phase, timestamp in (("before", 0), ("after", 2)):
                states.append(dict(name=name, phase=phase, time=timestamp, idle=60,
                                   top_cpu=[1], thermal="CPU_Speed_Limit = 100"))
        states[-1]["thermal"] = "CPU_Speed_Limit = 60"
        (self.path / "conditions.jsonl").write_text("\n".join(map(json.dumps, states)))
        with self.assertRaisesRegex(ValueError, "thermal"):
            verify.verify(self.path)

    def test_missing_memory(self):
        self.data["runs"][0]["memory_bytes"] = [[0, 0, 0]]
        self.reject()

    def test_replay_rejects_terminal_zero_rss(self):
        with (self.path / "trial1-rss.csv").open("a") as stream:
            print(self.data["runs"][-1]["unix_end"] + 1, 0, -1, sep=",", file=stream)
        self.reject()

    def test_clear_lane(self):
        self.data["runs"][1]["checkpoints"][0][1] = 0
        self.reject()

    def test_reencoded_clear_lane(self):
        # Recompress the IDAT stream with stored blocks, preserving every pixel.
        clear = (self.path / "trial1-clear.png").read_bytes()
        start = end = clear.index(b"IDAT") - 4
        stream = bytearray()
        while clear[end + 4:end + 8] == b"IDAT":
            size = struct.unpack_from(">I", clear, end)[0]
            stream.extend(clear[end + 8:end + 8 + size])
            end += 12 + size
        raw = zlib.decompress(stream)
        payload = b"IDAT" + zlib.compress(raw, level=0)
        chunk = struct.pack(">I", len(payload) - 4) + payload + struct.pack(">I", zlib.crc32(payload))
        cloud = clear[:start] + chunk + clear[end:]
        self.assertNotEqual(clear, cloud)
        (self.path / "trial1-cloud0.png").write_bytes(cloud)
        with self.assertRaisesRegex(ValueError, "smoke pixel coverage"):
            verify.verify(self.path)

    def test_engine_error(self):
        with (self.path / "trial1.log").open("a") as stream:
            print("SCRIPT ERROR: test", file=stream)
        self.reject()

    def test_contradictory_flags(self):
        path = self.path / "build.json"
        build = json.loads(path.read_text())
        build["flags"].append("--legacy-presentation")
        path.write_text(json.dumps(build))
        self.reject()

    def test_rpg(self):
        row = self.data["runs"][0]
        row["slots"][-1] = 4
        row["slot_hist"]["1"] -= 1
        row["slot_hist"]["4"] = 1
        row["activations"][-1] = 0
        with self.assertRaisesRegex(ValueError, "wrong presentation"):
            verify.verify_run(row, 5, 2, verify.KITS["F"], [])

    def test_missing_modern_details(self):
        self.data["arenas"] = {arena: False for arena in verify.ARENAS}
        path = self.path / "build.json"
        build = json.loads(path.read_text())
        build["arenas"] = True
        path.write_text(json.dumps(build))
        self.reject()


class Portable(unittest.TestCase):
    def test_fullscreen_texture(self):
        verify.check_texture((2940, 1846), (6753, 3796))
        verify.check_texture((2560, 1664), (5120, 2880))
        with self.assertRaisesRegex(ValueError, "root texture"):
            verify.check_texture((2560, 1664), (1280, 720))

    def test_exit_rss_race(self):
        child = Mock(pid=123)
        with patch.object(run.subprocess, "run", return_value=Mock(stdout="0\n", returncode=0)):
            child.poll.return_value = 0
            self.assertIsNone(run.sample_rss(child))
            child.poll.return_value = None
            with self.assertRaisesRegex(RuntimeError, "live RSS"):
                run.sample_rss(child)

    def test_all_kit_slots(self):
        sequence = [2, 3, 7, 8, 4, 9, 5, 6, 10, 1]
        rows = []
        for skin in ("Human Resistance", "Biomech Infiltrator"):
            for carbine in (False, True):
                for kind in ("cold", "restart"):
                    swaps = [[lap, slot, 1, 2, True] for lap in range(4) for slot in sequence]
                    shots = [[i, verify.MODELS[i], True, 2, 1] for i in [1] + sequence[:-1]]
                    if carbine:
                        swaps, shots = [], [[1, "r6", True, 2, 1]]
                    quick = [] if carbine else [[slot, 1, 1, True, True, True] for slot in (5, 6, 10)]
                    rows.append(dict(skin=skin, kind=kind, deployment_ms=5, shots=shots,
                                     swaps=swaps, quick=quick))
        for stage in ("F", "H"):
            verify.events(rows, stage, verify.KITS[stage], True)
            swaps = rows[0]["swaps"]
            rows[0]["swaps"] = swaps[:len(sequence)]
            with self.assertRaisesRegex(ValueError, "swap sequence"):
                verify.events(rows, stage, verify.KITS[stage], True)
            rows[0]["swaps"] = swaps
            for field, wrong in ((1, 0), (1, 2), (2, 0), (2, 2), (3, False), (4, False), (5, False)):
                original = rows[0]["quick"][0][field]
                rows[0]["quick"][0][field] = wrong
                with self.assertRaisesRegex(ValueError, "quick throw"):
                    verify.events(rows, stage, verify.KITS[stage], True)
                rows[0]["quick"][0][field] = original
            for swap in rows[0]["swaps"]:
                swap[-1] = False
                with self.assertRaises(ValueError):
                    verify.events(rows, stage, verify.KITS[stage], True)
                swap[-1] = True

    def test_air_guard(self):
        with patch.object(guard, "read", side_effect=["Mac14,13", "Apple M2 Max"]):
            with self.assertRaises(SystemExit):
                guard.hardware()
        with patch.object(guard, "read", return_value='"HIDIdleTime" = 2000'):
            with self.assertRaises(SystemExit):
                guard.guard()

    def test_concurrent_guard_still_rejects_battery(self):
        queries = Barrier(3, timeout=3)

        def read(*args):
            queries.wait()
            if args[0] == "pmset":
                return "Battery Power"
            return '"HIDIdleTime" = 60000000000'

        with run.ThreadPoolExecutor(max_workers=2) as pool, patch.object(guard, "read", read):
            with self.assertRaisesRegex(SystemExit, "battery"):
                guard.guard(pool)

    def test_monitoring_gap(self):
        with self.assertRaisesRegex(ValueError, "sampling gap"):
            verify.coverage([.06, 1.14, 6.513, 11.558], 12, 3)


if __name__ == "__main__":
    if len(sys.argv) == 1:
        unittest.main(defaultTest="Portable")
    else:
        source = Path(sys.argv.pop(1))
        unittest.main()
