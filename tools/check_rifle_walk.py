"""Check the fixed-step capture and report pre-postprocessing screen coordinates."""
import csv
import math
from pathlib import Path
import sys


def read_walk(folder):
    with (folder / "trace.csv").open() as stream:
        rows = [{key: float(value) for key, value in row.items()} for row in csv.DictReader(stream)]
    assert [r["tick"] for r in rows] == list(range(900))
    assert rows[0]["z"] - rows[448]["z"] > 18 and rows[250]["fov"] < 57
    assert rows[300]["ammo"] == 26 and rows[475]["ammo"] == 30
    assert rows[809]["reload"] > 0 and rows[810]["reload"] == 0 and rows[810]["slot"] == 2
    assert rows[899]["slot"] == 1 and rows[899]["ammo"] == 29
    reload = rows[360:474]
    assert all(r["reload"] > 0 for r in reload)
    walk = [r["palm_y"] for r in rows[37:95]]
    print(folder.name, "walk palm vertical range %.2f px" % (max(walk) - min(walk)))
    for part in ("palm", "mag"):
        off = sum(r[part + "_y"] >= 720 for r in reload)
        print(part, off, "below frame of", len(reload))
        if folder.name in ("study", "realism"):
            assert off <= 12
    for tick in (389, 408, 425):
        r = rows[tick]
        print(tick, "palm %.1f, %.1f  magazine %.1f, %.1f" %
              (r["palm_x"], r["palm_y"], r["mag_x"], r["mag_y"]))
        if folder.name in ("study", "realism"):
            assert max(r["palm_y"], r["mag_y"]) < 720
    clearance = min(math.hypot(r["muzzle_x"] - 640, r["muzzle_y"] - 360) for r in reload)
    print("minimum muzzle distance from center %.1f px" % clearance)
    if folder.name in ("study", "realism"):
        assert clearance > 75
    if folder.name == "realism":
        cues = [line.split() for line in (folder / "run.log").read_text().splitlines()
                if line.startswith("Contact ")]
        expected = [("release", .47), ("out", .63), ("seat", 1.23), ("grip", 1.83)]
        assert len(cues) == 6
        for i, (_, name, tick, _, remaining) in enumerate(cues):
            cue, seconds = expected[i % 4]
            row = rows[int(tick)]
            assert name == cue and row["reload"] == float(remaining)
            assert seconds <= 1.90 - row["reload"] < seconds + 1 / 60
        print("Six contact crossings matched, no late seat or grip after swap")
    return rows


base = Path(sys.argv[1])
before = read_walk(base / "baseline")
for mode in ("study", "realism"):
    after = read_walk(base / mode)
    for a, b in zip(before, after):
        for key in ("x", "z", "yaw", "fov", "slot", "ammo", "reserve", "reload"):
            assert a[key] == b[key], (mode, a["tick"], key)
    print(mode, "900 matched gameplay samples")
