"""Verify rendered Bio-Vault routes, including the sparse camera matrix."""
import csv
import json
import math
from pathlib import Path
import subprocess
import sys


def movement(rows):
    assert [r["tick"] for r in rows] == list(range(900))
    assert rows[18]["x"] < rows[0]["x"] - .5
    assert rows[57]["x"] > rows[18]["x"] + 1.4
    assert rows[0]["z"] > 16 > rows[95]["z"] > 12
    assert all((r["x"], r["z"]) == (rows[95]["x"], rows[95]["z"]) for r in rows[95:359])
    assert rows[180]["yaw"] > .35 and abs(rows[225]["yaw"]) < .01
    assert all(r["ads"] and r["fov"] < 57 for r in rows[250:315])
    assert rows[269]["ammo"] == 30 and rows[288]["ammo"] == 26
    assert all(rows[i]["z"] < rows[i-1]["z"] for i in range(360, 474))
    assert rows[360]["z"] > 9 > rows[473]["z"] > 6 > rows[540]["z"]
    assert all((r["actor"] != -99) == (360 <= r["tick"] < 474) for r in rows)
    crossing = rows[360:474]
    assert all(r["reload"] > 0 for r in crossing)
    assert crossing[0]["actor"] < -1.6 and crossing[-1]["actor"] > 1.6
    assert all(a["actor"] < b["actor"] for a, b in zip(crossing, crossing[1:]))
    feet = [r["leg"] for r in crossing if abs(r["actor"]) < 1.6]
    assert max(feet) - min(feet) > .1
    assert rows[475]["ammo"] == 30 and rows[475]["reserve"] == 116
    assert rows[576]["x"] > -1.5 and -5.31 < rows[664]["x"] < -5.2
    assert all(r["crouch"] and r["eye"] < 1.1 for r in rows[690:715])
    assert not rows[760]["crouch"] and rows[760]["eye"] > 1.55
    assert rows[720]["yaw"] > 1.5 and -2.4 < rows[760]["yaw"] < -2.3
    assert rows[764]["ammo"] == 30 and rows[765]["ammo"] == 29
    assert all(r["reload"] > 0 for r in rows[785:835])
    for r in rows[835:]:
        assert r["slot"] == (2 if r["tick"] < 867 else 1)
        assert r["reload"] == 0 and r["ammo"] == 29 and r["reserve"] == 116


def read_walk(folder, width=1280, fov=78, matrix=False):
    with (folder / "trace.csv").open() as stream:
        rows = [{key: float(value) for key, value in row.items()} for row in csv.DictReader(stream)]
    print(folder.name)
    movement(rows)
    assert abs(rows[150]["fov"] - fov) < .01
    reload = rows[360:474]
    walk = [r["palm_y"] for r in rows[37:87]]
    print("walk palm vertical range %.2f px" % (max(walk) - min(walk)))
    for part in ("palm", "mag"):
        off = sum(not (0 <= r[part + "_y"] < 720 and 0 <= r[part + "_x"] < width) for r in reload)
        print(part, off, "outside frame of", len(reload))
        if folder.name != "baseline":
            # At minimum FOV the magazine starts below frame in low carry.
            limit = 14 if fov == 60 and part == "mag" else 12
            assert off <= limit
            for tick in (389, 398, 408, 425, 434):
                assert 0 < rows[tick][part + "_y"] < 720
                assert 0 < rows[tick][part + "_x"] < width
    if not matrix:
        for tick in (389, 408, 425):
            r = rows[tick]
            print(tick, "palm %.1f, %.1f  magazine %.1f, %.1f" %
                  (r["palm_x"], r["palm_y"], r["mag_x"], r["mag_y"]))
    clearance = min(math.hypot(r["muzzle_x"] - width/2, r["muzzle_y"] - 360) for r in reload)
    print("minimum muzzle distance from center %.1f px" % clearance)
    if folder.name != "baseline":
        assert clearance > (75 if fov == 78 else 50)
    if matrix or folder.name == "realism":
        gap = min(r["tip_gap"] for r in rows[576:720])
        grip = max(r["grip_mm"] for r in rows)
        print("closest muzzle %.1f mm, max locked wrist drift %.5f mm" % (1000*gap, grip))
        assert gap > 0 and grip <= 5
        assert all(.38 < r["wall"] < .45 for r in rows[664:715])
        log = (folder / "run.log").read_text().splitlines()
        cues = [line.split() for line in log if line.startswith("Contact ")]
        expected = [("release", .47), ("out", .63), ("seat", 1.23), ("grip", 1.83)]
        assert [int(c[2]) for c in cues] == [389, 398, 434, 470, 814, 823], cues
        for i, (_, name, tick, _, remaining) in enumerate(cues):
            cue, seconds = expected[i % 4]
            row = rows[int(tick)]
            assert name == cue and row["reload"] == float(remaining)
            assert seconds <= 1.90 - row["reload"] < seconds + 1 / 60
        if matrix:
            for tick in (50, 250, 280, 389, 398, 411, 425, 434, 470, 664, 704, 899):
                assert (folder / f"{tick:03}.jpg").stat().st_size > 0
            dots = [line.split() for line in log if line.startswith("Dot ")]
            assert [d[1] for d in dots] == ["250", "280"]
            for _, tick, count, error in dots:
                print("dot", tick, count, "pixels, error", error)
                assert int(count) > 0 and float(error) <= 1
            motion = max(abs(r[k]) for k in ("shake_x", "shake_y", "roll") for r in rows)
            assert (motion == 0) == folder.name.endswith("--still")
    return rows


def compare(before, after):
    for a, b in zip(before, after):
        for key in ("x", "z", "yaw", "slot", "ammo", "reserve", "reload", "ads", "crouch", "actor"):
            assert a[key] == b[key], (a["tick"], key)
        if before[0]["fov"] == after[0]["fov"]:
            assert a["fov"] == b["fov"]
    print("900 matched gameplay samples")


def check_movie(path):
    info = subprocess.check_output(["ffprobe", "-v", "error", "-show_streams",
                                    "-of", "json", path], timeout=15)
    video, audio = json.loads(info)["streams"]
    assert video["nb_frames"] == "450" and video["avg_frame_rate"] == "30/1"
    assert (video["width"], video["height"]) == (1280, 720)
    assert audio["channels"] == 2 and abs(float(audio["duration"]) - 15) < .04
    pcm = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path,
                                   "-vn", "-f", "s16le", "-"], timeout=15)
    assert any(pcm), "silent movie"


if __name__ == "__main__":
    base = Path(sys.argv[1])
    if "--matrix" in sys.argv:
        reference = read_walk(base / "78-1280x720", matrix=True)
        for width in (1280, 1152, 1680):
            for fov in (60, 78, 110):
                if (width, fov) != (1280, 78):
                    compare(reference, read_walk(base / f"{fov}-{width}x720", width, fov, True))
        fast = read_walk(base / "78-1280x720--fast", matrix=True)
        # The two runs must actually differ in speed as they reach the wall.
        for route, low, high in ((reference, 1, 4), (fast, 5, 8)):
            speeds = [(a["x"] - b["x"]) * 60 for a, b in zip(route[605:664], route[606:665])
                      if .55 < a["wall"] < 1.1]
            print("approach m/s", min(speeds), max(speeds))
            assert low < min(speeds) <= max(speeds) < high
        for flag in ("--still", "--no-filter"):
            compare(reference, read_walk(base / ("78-1280x720" + flag), matrix=True))
    else:
        before = read_walk(base / "baseline")
        for mode in ("study", "realism"):
            compare(before, read_walk(base / mode))
        for mode in ("baseline", "study", "realism"):
            check_movie(base / (mode + ".mp4"))
