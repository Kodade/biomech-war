"""Run an offline, real-display probe against a local Git commit."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
import guard
from verify import command_flags, check_log

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=REPO, timeout=60, text=True).strip()


def sample_rss(child):
    sample = subprocess.run(["ps", "-o", "rss=", "-p", str(child.pid)],
                            capture_output=True, text=True, timeout=3)
    value = sample.stdout.strip()
    if not sample.returncode and value.isdigit() and int(value) > 0:
        return int(value)
    # macOS ps can see a zero-RSS zombie between the loop poll and process exit.
    if child.poll() is not None:
        return None
    raise RuntimeError(f"Invalid live RSS sample {value!r}")


def launch(engine, game, out, name, build, timeout, flags):
    if build["acceptance"]:
        guard.record(out, name, "before")
    home = out / name
    home.mkdir()
    env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
               TMPDIR=str(home) + "/", XDG_DATA_HOME=str(home / "data"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"),
               QA_MODE=build["mode"], QA_STAGE=build["stage"], QA_SHA=build["sha"],
               QA_ARENAS=str(int(build["arenas"])), QA_OUT=str(out), QA_NAME=name)
    log = out / f"{name}.log"
    cmd = [engine, "--path", game, "--audio-driver", "Dummy", *flags]
    with ThreadPoolExecutor(max_workers=2) as pool, log.open("w") as stream, \
            (out / f"{name}-rss.csv").open("w") as rss:
        rss.write("unix_s,rss_KiB,idle_s\n")
        with subprocess.Popen(cmd, cwd=game, env=env, stdout=stream,
                              stderr=subprocess.STDOUT) as child:
            deadline = time.monotonic() + timeout
            try:
                while child.poll() is None:
                    started = time.monotonic()
                    if started >= deadline:
                        raise TimeoutError(log)
                    idle = guard.guard(pool) if build["acceptance"] else -1
                    value = sample_rss(child)
                    if value is None:
                        break
                    rss.write(f"{time.time()},{value},{idle}\n")
                    # Count observer work against the one-second interval.
                    time.sleep(max(0, started + 1 - time.monotonic()))
            finally:
                if child.poll() is None:
                    child.kill()
    if build["acceptance"]:
        guard.record(out, name, "after")
    check_log(log)
    if child.returncode:
        raise SystemExit(f"Godot failed ({child.returncode}), inspect {log}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["smoke", "events", "warm", "stress"])
    parser.add_argument("--revision", default="HEAD")
    parser.add_argument("--legacy-presentation", action="store_true")
    parser.add_argument("--stage", required=True, choices=["D", "E", "F", "H"])
    parser.add_argument("--arenas", action="store_true", help="also check H on an earlier kit")
    parser.add_argument("--acceptance", action="store_true", help="guarded M2 Air only")
    args = parser.parse_args()
    if args.acceptance and (args.mode == "smoke" or sys.platform != "darwin"):
        parser.error("Air acceptance requires a fullscreen mode on macOS")
    model = guard.hardware() if args.acceptance else "diagnostic"
    if args.acceptance:
        guard.guard()
    engine = shutil.which(os.environ.get("GODOT", "godot"))
    if not engine:
        parser.error("Set GODOT to the Godot 4.7.2 executable")
    sha = git("rev-parse", "--verify", "--end-of-options", args.revision + "^{commit}")
    out = Path(tempfile.mkdtemp(prefix=f"bmw-{args.mode}-{sha[:8]}-")).resolve()
    print(out, flush=True)
    for source in ("probe.gd", "run.py", "verify.py", "guard.py"):
        shutil.copy(HERE / source, out)
    shutil.copy(REPO / "tests/throwable_visibility.gd", out)
    flags = command_flags(args.mode, args.legacy_presentation)
    build = dict(stage=args.stage, arenas=args.arenas or args.stage == "H",
                 acceptance=args.acceptance, model=model, sha=sha, os=platform.platform(),
                 engine=str(Path(engine).resolve()),
                 flags=flags, mode=args.mode, legacy=args.legacy_presentation,
                 audio="Dummy", python=platform.python_version())
    (out / "build.json").write_text(json.dumps(build, indent=2))

    # Import only committed assets, leaving even Godot's generated files outside the checkout.
    with tempfile.TemporaryDirectory(dir=out) as scratch:
        game = Path(scratch)
        archive = game / "source.tar"
        git("archive", "--output", str(archive), sha)
        subprocess.run(["tar", "-xf", archive], cwd=game, check=True, timeout=90)
        archive.unlink()
        shutil.copy(out / "probe.gd", game / "qa_probe.gd")
        # Earlier comparison builds predate this shared test helper.
        shutil.copy(out / "throwable_visibility.gd", game / "tests/throwable_visibility.gd")
        launch(build["engine"], game, out, "import", build, 180, ["--headless", "--import"])
        timeout = {"stress": 680, "warm": 120, "events": 240, "smoke": 150}[args.mode]
        for i in range(3 if args.mode == "warm" else 1):
            launch(build["engine"], game, out, f"trial{i+1}", build, timeout, flags)
    return subprocess.run([sys.executable, out / "verify.py", out], timeout=30).returncode


if __name__ == "__main__":
    sys.exit(main())
