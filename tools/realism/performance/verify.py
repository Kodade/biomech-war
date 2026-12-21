"""Replay raw evidence without starting Godot. A warm target miss exits 1."""
from collections import Counter
import csv
import json
import math
from pathlib import Path
import re
import struct
import sys
import zlib

from guard import check_thermal

WORKLOADS = {"events": [], "warm": [(5, 60)], "stress": [(8, 600)],
             "smoke": [(5, 2), (8, 2)]}


def require(condition, message):
    if not condition:
        raise ValueError(message)


MODELS = ["", "ar15", "mp5", "pistol_1911", "rpg7", "frag", "flashbang",
          "shotgun_m870", "sniper_m24", "plasma_rifle", "smoke"]
KITS = {"D": {1}, "E": {1, 3, 8}, "F": set(range(1, 11)), "H": set(range(1, 11))}
ARENAS = ["sector7_ruins", "foundry_09", "deadlock_bridge", "switchyard_12"]


def command_flags(mode, legacy):
    window = ["--windowed", "--resolution", "1280x720"] if mode == "smoke" else ["--fullscreen"]
    return window + ["--max-fps", "60", "--script", "res://qa_probe.gd", "--",
                     "--legacy-presentation" if legacy else "--realism"]


def check_log(path):
    log = path.read_text()
    require("Godot Engine v4.7.2." in log and not re.search(r"ERROR:|SCRIPT ERROR|Parse Error|CRASH", log),
            f"engine log {path}")


def dimensions(value):
    match = re.fullmatch(r"\((\d+)(?:\.0)?, (\d+)(?:\.0)?\)", value)
    require(match and int(match[1]) >= 1280 and int(match[2]) >= 720, "invalid dimensions")
    return tuple(map(int, match.groups()))


def check_texture(window, texture):
    # Godot reports the letterboxed 16:9 canvas after content scaling.
    # Integer rounding can occur both before and after the stretch.
    scale = min(window[0] / 1280, window[1] / 720)
    for actual, base in zip(texture, (1280, 720)):
        require(abs(actual - base * scale ** 2) <= scale + 1, "root texture")


def brightness(path):
    """Read the probe's 8-bit RGB(A) PNG and sample the same 40 x 20 grid as Godot."""
    png = path.read_bytes()
    require(png.startswith(b"\x89PNG\r\n\x1a\n") and png[12:16] == b"IHDR", "PNG")
    width, height, depth, color, compression, filters, interlace = struct.unpack(">IIBBBBB", png[16:29])
    require((width, height, depth) == (320, 180, 8) and color in (2, 6)
            and compression == filters == interlace == 0, "checkpoint format")
    channels = 3 if color == 2 else 4
    stride = width * channels + 1
    compressed = bytearray()
    offset = 8
    while offset < len(png):
        size, tag = struct.unpack_from(">I4s", png, offset)
        end = offset + 8 + size
        require(zlib.crc32(png[offset + 4:end]) == struct.unpack_from(">I", png, end)[0], "PNG CRC")
        if tag == b"IDAT":
            compressed.extend(png[offset + 8:end])
        offset = end + 4
    decoder = zlib.decompressobj()
    raw = decoder.decompress(compressed, stride * height + 1)
    require(tag == b"IEND" and decoder.eof and len(raw) == stride * height, "PNG data")

    # Undo the PNG row predictor before taking HSV value (maximum RGB).
    previous = bytearray(stride - 1)
    samples = []
    for y in range(height):
        start = y * stride
        method = raw[start]
        require(method <= 4, "PNG row filter")
        row = bytearray(raw[start + 1:start + stride])
        for i, value in enumerate(row):
            left = row[i - channels] if i >= channels else 0
            above = previous[i]
            if method == 4:  # Paeth predictor
                corner = previous[i - channels] if i >= channels else 0
                estimate = left + above - corner
                predictor = min((left, above, corner), key=lambda v: abs(estimate - v))
            else:
                predictor = (0, left, above, (left + above) // 2)[method]
            row[i] = (value + predictor) & 255
        if y in range(50, 130, 4):
            samples.extend(max(row[i:i + 3]) for i in range(80 * channels, 240 * channels, 4 * channels))
        previous = row
    return samples


def events(rows, stage, active, brief):
    full = stage in ("F", "H")
    skins = ["Human Resistance"] if stage == "D" else ["Human Resistance", "Biomech Infiltrator"]
    sequence = [2, 3, 7, 8, 4, 9, 5, 6, 10, 1] if full else [2, 3, 7, 8, 1]
    expected = [(skin, carbine, label) for skin in skins for carbine in range(2 if full else 1)
                for label in ("cold", "restart")]
    require(len(rows) == len(expected), "deployment count")
    for row, (skin, carbine, label) in zip(rows, expected):
        require(row["skin"] == skin and row["kind"] == label and 0 < row["deployment_ms"] < 240000,
                "deployment")
        laps = 1 if brief and not full else 4
        order = [] if carbine else [(lap, slot) for lap in range(laps) for slot in sequence]
        require([(s[0], s[1]) for s in row["swaps"]] == order, "swap sequence")
        quick = [[slot, 1, 1, bool(active), bool(active), bool(active)] for slot in (5, 6, 10)]
        require(row.get("quick", []) == (quick if full and not carbine else []), "quick throw")
        for _, slot, equip, frame, enabled in row["swaps"]:
            require(240000 > frame >= equip > 0 and enabled is (slot in active), "swap")
        shots = [1] if carbine else [1] + [s for s in sequence[:-1] if s in KITS[stage]]
        require([s[0] for s in row["shots"]] == shots, "shot order")
        for slot, model, enabled, elapsed, used in row["shots"]:
            require(model == ("r6" if carbine else MODELS[slot]) and enabled is (slot in active)
                    and 0 < elapsed < 240000 and used > 0, "first shot")
        print(skin, label, row["deployment_ms"], "ms", len(shots), "shots")


def coverage(times, length, tolerance):
    points = [0, *times, length]
    require(times and all(0 <= b - a <= tolerance for a, b in zip(points, points[1:])),
            "sampling gap")


def verify_run(row, bots, duration, active_slots, rss):
    raw = row.pop("interval_us")
    times = sorted(raw)
    slots = row.pop("slots")
    activations = row.pop("activations")
    n = len(times)
    require(n > 0 and n == row["frames"] == len(slots) == len(activations), "frame count")
    require(row["seconds"] == duration and min(times) > 0 and sum(times) >= duration * 1e6,
            "incomplete timing")
    require(row["active_hist"] == {str(bots): n}, "enemy count")
    clouds = row["smoke_hist"]
    require(sum(clouds.values()) == n and (min(map(int, clouds)) >= 1 if bots == 8
                                          else clouds == {"0": n}), "smoke coverage")
    require(dict(Counter(map(str, slots))) == row["slot_hist"], "slot histogram")
    elapsed = 0
    previous = 1
    changes = []
    for slot, active, interval in zip(slots, activations, raw):
        if slot != previous:
            changes.append([elapsed, slot, bool(active)])
        elapsed += interval
        previous = slot
        require(slot == 1 or (bots == 5 and slot == 4), "unexpected weapon")
        require(active == int(slot in active_slots), "wrong presentation")
    require(changes == [entry[:3] for entry in row["transitions"]], "slot transitions")
    for elapsed, active in row["rpg_pickups"]:
        require(bots == 8 and 0 <= elapsed < duration * 1e6 and active is (4 in active_slots), "RPG")
    if duration == 60:
        require(4 in slots and slots[0] == 1, "missing warm pickup")
    require(row["over20"] == sum(t > 20000 for t in times), "slow frames")
    require(sum(times) - raw[-1] < duration * 1e6, "excess duration")
    require(math.isclose(n * 1e6 / sum(times), row["fps"]), "FPS")
    for p in (95, 99):
        require(times[math.ceil(n * p / 100) - 1] == round(row[f"p{p}_ms"] * 1000),
                f"p{p} mismatch")
    memory = row.pop("memory_bytes")
    window = [v for t, v in rss if row["unix_start"] <= t <= row["unix_end"]]
    start, end = row["unix_start"], row["unix_end"]
    require(abs(end - start - sum(times) / 1e6) < .1, "wall time")
    coverage([t - start for t, _ in rss if start <= t <= end], end - start, 2.2)
    coverage([m[0] / 1e6 for m in memory], end - start + .001, 1.6)
    require(len(window) >= max(1, int(duration * .75)) and min(window) > 0
            and len(memory) == duration and all(a > 0 and b > 0 for _, a, b in memory), "missing memory samples")
    row["peak_rss_KiB"] = max(window)
    row["peak_static_bytes"] = max(m[1] for m in memory)
    row["peak_video_bytes"] = max(m[2] for m in memory)
    print(bots, "active", row["slot_hist"], f'{row["fps"]:.3f} FPS',
          row["p95_ms"], row["p99_ms"], "p95/p99 ms", max(window) / 1024, "MiB RSS")


def verify(folder):
    build = json.loads((folder / "build.json").read_text())
    mode = build["mode"]
    stage = build["stage"]
    modern = not build["legacy"]
    require(stage in KITS, "unknown profile")
    active = KITS[stage] if modern else set()
    require(all(type(build[key]) is bool for key in ("legacy", "acceptance", "arenas"))
            and mode in WORKLOADS and build["engine"] and build["os"] and build["python"]
            and build["flags"] == command_flags(mode, not modern)
            and build["audio"] == "Dummy" and re.fullmatch("[0-9a-f]{40}", build["sha"])
            and (stage != "H" or build["arenas"]), "manifest")
    check_log(folder / "import.log")
    print("Air acceptance" if build["acceptance"] else "Diagnostic only")
    if build["acceptance"]:
        require(mode != "smoke" and build["model"] in ("Mac14,2", "Mac14,15"), "Air required")
        conditions = [json.loads(line) for line in (folder / "conditions.jsonl").read_text().splitlines()]
        names = ["import", "trial1"] + (["trial2", "trial3"] if mode == "warm" else [])
        require([(c["name"], c["phase"]) for c in conditions] ==
                [(name, phase) for name in names for phase in ("before", "after")], "guard sequence")
        for index, name in enumerate(names):
            before, after = conditions[2 * index:2 * index + 2]
            for state in (before, after):
                check_thermal(state["thermal"])
                require(state["idle"] >= 30 and state["top_cpu"], "guard")
            with (folder / f"{name}-rss.csv").open() as stream:
                checks = list(csv.DictReader(stream))
            require(checks and all(float(r["idle_s"]) >= 30 for r in checks), "input")
            coverage([float(r["unix_s"]) - before["time"] for r in checks],
                     after["time"] - before["time"], 3.0)
    brief = mode == "smoke"
    display = None
    passed = True
    for i in range(3 if mode == "warm" else 1):
        name = f"trial{i+1}"
        data = json.loads((folder / f"{name}.json").read_text())
        check_log(folder / f"{name}.log")
        require(data["sha"] == build["sha"] and data["stage"] == stage and data["mode"] == mode
                and data["args"] == build["flags"][-1:], "probe identity")
        require(data["arenas"] == ({key: modern for key in ARENAS} if build["arenas"] else {}), "arenas")
        screen = dimensions(data["screen"])
        window, texture = map(dimensions, data["dimensions"])
        check_texture(window, texture)
        require((window == texture == (1280, 720)) if brief else
                (window[0] == screen[0] and .85 <= window[1] / screen[1] <= 1), "window")
        if build["acceptance"]:
            require(data["driver"] == "metal" and data["gpu"].startswith("Apple M2 ("), "Air GPU")
        require(data["valid"] and data["engine"].startswith("4.7.2-"), "engine or workload")
        if data["focus_lost"]:
            require(brief, "lost focus during fullscreen trial")
            print("Window lost focus. Instrumentation only.")
        require(data["fullscreen"] == (not brief) and data["cap"] == 60 and data["bodycam"]
                and data["msaa_enum"] == 1 and abs(data["scale"] - .4) < 1e-6
                and data["renderer"] == "forward_plus" and data["vsync"] == 1, "display")
        require(data["realism_active"] == modern and data["seed"] == 10299
                and data["warmup_s"] == (4 if brief else 15), "probe config")
        dims = (data["screen"], data["dimensions"], data["gpu"], data["driver"])
        require(display is None or dims == display, "display changed")
        display = dims
        print(name, dims)
        if mode in ("events", "smoke"):
            events(data["events"], stage, active, brief)
        else:
            require(not data["events"], "unexpected events")
        expected = WORKLOADS[mode]
        require(len(data["runs"]) == len(expected), "run count")
        with (folder / f"{name}-rss.csv").open() as stream:
            samples = list(csv.DictReader(stream))
            rss = [(float(r["unix_s"]), int(r["rss_KiB"])) for r in samples]
        require(len(rss) > 1 and all(v > 0 for _, v in rss), "process memory")
        coverage([t - rss[0][0] for t, _ in rss], rss[-1][0] - rss[0][0], 3)
        data["process_peak_rss_KiB"] = max(v for _, v in rss)
        for row, (bots, duration) in zip(data["runs"], expected):
            if bots == 8:
                require(len(row["checkpoints"]) == math.ceil(duration / 60), "smoke checkpoints")
                clear = brightness(folder / f"{name}-clear.png")
                for j, (t, changed) in enumerate(row["checkpoints"]):
                    cloud = brightness(folder / f"{name}-cloud{j}.png")
                    count = sum(abs(a - b) > .04 * 255 for a, b in zip(clear, cloud))
                    require(0 <= t - j * 60000000 < 1000000 and count == changed and count >= 160,
                            "smoke pixel coverage")
            verify_run(row, bots, duration, active, rss)
            if mode == "warm":
                hit = row["fps"] >= 59 and row["p95_ms"] <= 20
                row["target_met"] = hit
                print("PASS" if hit else "MISS")
                passed &= hit
        (folder / f"{name}-summary.json").write_text(json.dumps(data, indent=2))
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(verify(Path(sys.argv[1])))
