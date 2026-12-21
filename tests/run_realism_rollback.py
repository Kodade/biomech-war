"""Launch each rollback phase in a fresh process sharing one disposable home."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PHASES = {
    "seed": [],
    "default": [],
    "legacy": ["--legacy-presentation"],
    "combined": ["--legacy-presentation", "--realism"],
    "invalid": [],
    "missing": [],
    "recovered": [],
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", action="store_true", help="also render bounded HUD stills")
    args = parser.parse_args()
    out = Path(tempfile.mkdtemp(prefix="realism-rollback-")).resolve()
    print("Evidence", out, flush=True)
    with tempfile.TemporaryDirectory(dir=out) as home:
        env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, ROLLBACK_HOME=home,
                   XDG_DATA_HOME=home + "/data", XDG_CONFIG_HOME=home + "/config",
                   XDG_CACHE_HOME=home + "/cache")
        profile = None
        for phase in PHASES:
            for render in ([False, True] if args.capture and phase != "seed" else [False]):
                label = phase + ("-camera" if render else "")
                log = out / (label + ".log")
                display = ["--windowed", "--resolution", "1280x720"] if render else ["--headless"]
                env["ROLLBACK_IMAGE"] = str(out / phase) if render else ""
                cmd = [env.get("GODOT", "godot"), *display, "--fixed-fps", "60",
                       "--quit-after", "180" if render else "6000",
                       "-s", "res://tests/test_realism_rollback.gd", "--", phase, *PHASES[phase]]
                with log.open("w") as stream:
                    result = subprocess.run(cmd, cwd=ROOT, env=env, timeout=90,
                                            stdout=stream, stderr=subprocess.STDOUT)
                output = log.read_text()
                if result.returncode or "ERROR:" in output or "PASS rollback " + phase not in output:
                    raise SystemExit(f"{log}\n{output[-3000:]}")
                if profile is None:
                    profile, = Path(home).rglob("profile.cfg")
                    saved = profile.read_bytes()
                elif profile.read_bytes() != saved:
                    raise SystemExit(f"{label} changed profile.cfg")
                print("PASS", label, flush=True)


if __name__ == "__main__":
    main()
