"""Headless smoke checks for trusted, freshly exported desktop packages."""

import argparse
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MODES = {"default": [], "legacy": ["--legacy-presentation"]}
MENU = "Completed load for: 'res://scenes/main.tscn'"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def game(folder, label, executable, *args, expect=(), menu_mode=None):
    profile = folder / label
    profile.mkdir()
    env = {key: os.environ[key] for key in ("PATH", "SystemRoot", "WINDIR", "LANG") if key in os.environ}
    for key in ("HOME", "CFFIXED_USER_HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "TMPDIR",
                "TEMP", "TMP", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
        env[key] = str(profile)
    log = profile / "godot.log"
    console = profile / "console.log"
    command = [executable, "--headless", "--quit-after", "180", "--log-file", log, *args]
    if menu_mode:
        command.extend(["--verbose", "--", "--desktop-smoke", *MODES[menu_mode]])
    failure = None
    try:
        with console.open("wb") as output:
            result = subprocess.run(command, cwd=profile, env=env, timeout=65,
                                    stdout=output, stderr=subprocess.STDOUT)
        if result.returncode:
            failure = f"exit {result.returncode}"
    except (OSError, subprocess.TimeoutExpired) as exc:
        failure = str(exc)

    # GUI templates may only write to Godot's log. Inspect both for failures.
    logs = [path.read_text(errors="replace") for path in (console, log) if path.exists()]
    text = "\n".join(logs)
    errors = re.search(r"^.*(?:ERROR:|WARNING:|^FAIL\b|crashed with signal).*", text, re.M)
    if errors:
        failure = failure or errors[0][:300]
    if menu_mode:
        expect = (*expect, MENU)
        mode = {"default": "REALISM", "legacy": "LEGACY"}[menu_mode]
        # Console and file logs can duplicate the same complete marker.
        markers = {line for line in text.splitlines() if line.startswith("DESKTOP_SMOKE ")}
        if markers != {f"DESKTOP_SMOKE menu_ready mode={mode}"}:
            failure = failure or f"expected menu ready in {mode}"
    for marker in ("Godot Engine v4.7.2.stable.", *expect):
        if marker not in text:
            failure = failure or f"missing {marker}"
    if failure:
        # Hosted runners discard profiles. Keep the end of each stream in CI.
        tail = "\n".join("  | " + line for stream in logs
                         for line in stream[-1500:].splitlines()[-12:])
        raise RuntimeError(f"{profile}: {failure}\n{tail or '  (no output)'}")
    print("PASS", folder.name, label, flush=True)
    return text


def check_pack(folder, engine, pack, version):
    def run(label, *args, expect, source=pack):
        return game(folder, label, engine, "--main-pack", source, *args, expect=expect)

    runtime = ["--script", "res://tests/test_rifle_runtime.gd"]
    fallback = ["PASS ordinary procedural pose", "PASS procedural gloves"]
    run("inspect", "--script", HERE / "inspect_pack.gd",
        expect=[f"Version {version}\n", "PASS imported rig and poses"])
    run("light", "--script", "res://tests/test_vault_light.gd", expect=["Vault light PASS"])
    for mode, user_args in MODES.items():
        flags = ["--", *user_args] if user_args else []
        game(folder, mode + "-menu", engine, "--main-pack", pack, menu_mode=mode)
        paths = ["scenes/bio_vault.tscn", "scenes/player.tscn", "scripts/realism/reflex.gdshader",
                 "shaders/server_lab.gdshader", "shaders/vault_glass.gdshader", "shaders/bodycam_post.gdshader"]
        text = run(mode + "-vault", "--verbose", "res://scenes/bio_vault.tscn", *flags,
                   expect=[f"Completed load for: 'res://{path}'" for path in paths])
        for asset in ("ar15.glb-", "resistance.glb-", "rifle_motion.gdc"):
            require((asset in text) == (mode == "default"), f"{folder}: unexpected {mode} load state for {asset}")
        checks = (["PASS low cover preserves camera and shot source", "PASS clear ADS above low cover",
                   "PASS Infiltrator Man", "PASS Infiltrator Woman", "PASS Resistance Woman",
                   "PASS MP5", "PASS R6", "PASS death"] if mode == "default" else
                  ["PASS procedural modes skip imported scenes", *fallback])
        run(mode + "-runtime", *runtime, *flags, expect=["PASS local rifle activation", *checks])
        run(mode + "-stride", "--max-fps", "60", "--script", "res://tests/test_realism_stride.gd",
            *flags, expect=["PASS realism stride"])

    run("invalid", *runtime, "--", "--invalid-rifle", "--expect-fallback",
        expect=["PASS invalid fixture reached the rifle factory", *fallback])
    # Hide one import entry without moving any offsets in the disposable pack.
    data = pack.read_bytes()
    for asset in ("arms/resistance", "rifle/ar15"):
        key = f"assets/realism/{asset}.glb.import".encode()
        require(data.count(key) == 1, f"Expected one import entry for {asset}")
        with tempfile.TemporaryDirectory(dir=folder) as scratch:
            damaged = Path(scratch) / "fixture.pck"
            damaged.write_bytes(data.replace(key, key[:-1] + b"x"))
            run("missing-" + asset.split("/")[0], *runtime, "--", "--expect-fallback",
                source=damaged, expect=["PASS missing scene reached the rifle factory", *fallback])


def check_content(pack, sha, version):
    licenses = pack.parent / "LICENSES"
    notices = [ROOT / "LICENSE", ROOT / "THIRD_PARTY_LICENSES.md", *ROOT.glob("assets/fonts/OFL-*.txt"),
               ROOT / "licenses/Godot-LICENSE.txt", ROOT / "licenses/Godot-COPYRIGHT.txt"]
    require(len(notices) == 7, "Review packaged notice list")
    for notice in notices:
        require((licenses / notice.name).read_text() == notice.read_text(), f"Wrong notice {notice}")
    source = f"BioMech War source: https://github.com/Kodade/biomech-war/tree/{sha}\n"
    require((licenses / "SOURCE.txt").read_text() == source, f"Wrong source for {pack}")
    short = ".".join(version.split("-")[0].split(".")[:3])
    if pack.suffix == ".pck":
        info = plistlib.loads((pack.parents[1] / "Info.plist").read_bytes())
        for key in ("CFBundleShortVersionString", "CFBundleVersion"):
            require(info[key] == short, f"Wrong {key}")
    elif pack.suffix == ".exe":
        data = pack.read_bytes()
        start = data.index("VS_VERSION_INFO".encode("utf-16le"))
        offset = data.index(bytes.fromhex("bd04effe"), start, start + 64)
        major, minor, patch = map(int, short.split("."))
        expected = (major << 16 | minor, patch << 16)
        require(struct.unpack_from("<4I", data, offset + 8) == expected * 2, "Wrong Windows versions")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dist", type=Path, help="directory containing the three archives")
    parser.add_argument("sha", help="full source commit")
    parser.add_argument("--godot", type=Path, help="Godot 4.7.2 editor for all pack checks")
    args = parser.parse_args()
    require(re.fullmatch("[0-9a-f]{40}", args.sha), "Expected full source SHA")
    config = (ROOT / "scripts/game_config.gd").read_text()
    version = re.search(r'^const APP_VERSION.*?"([^"]+)"', config, re.M)[1]
    proof = Path(tempfile.mkdtemp(prefix="desktop-smoke-"))
    print(proof, flush=True)
    targets = {"win32": ("Windows.zip", "BioMechWar.exe"),
               "linux": ("Linux.tar.gz", "BioMechWar.x86_64"),
               "darwin": ("macOS.zip", "BioMech War.app/Contents/Resources/BioMech War.pck")}
    require(sys.platform in targets, "Unsupported native platform")
    for platform, (archive, relative) in targets.items():
        if not args.godot and platform != sys.platform:
            continue
        folder = proof / platform
        with tempfile.TemporaryDirectory(dir=proof, prefix="unpack-") as unpack:
            folder.mkdir()
            package = args.dist / ("BioMechWar-" + archive)
            if platform == "darwin" and sys.platform == platform:
                # Preserve executable bits and sign only this temporary local copy.
                subprocess.run(["unzip", "-q", package, "-d", unpack], check=True, timeout=65)
                app = Path(unpack) / "BioMech War.app"
                subprocess.run(["codesign", "--force", "--sign", "-", app], check=True, timeout=65)
                subprocess.run(["codesign", "--verify", "--strict", "--deep", app], check=True, timeout=65)
            else:
                options = {"filter": "data"} if platform == "linux" else {}
                shutil.unpack_archive(package, unpack, **options)
            pack = Path(unpack) / relative
            check_content(pack, args.sha, version)
            if platform == sys.platform:
                exe = app / "Contents/MacOS/BioMech War" if platform == "darwin" else pack
                for mode in MODES:
                    game(folder, "native-" + mode, exe, menu_mode=mode)
            if args.godot:
                check_pack(folder, args.godot.resolve(), pack, version)
    print("PASS desktop smoke")


if __name__ == "__main__":
    main()
