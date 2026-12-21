"""Publish the latest stable desktop docs from Air, using its local Wrangler login."""
import argparse
import fcntl
import json
import os
import re
import subprocess
import tempfile
import time
from datetime import datetime
from pathlib import Path

from site_release import latest_tag

REPO = "Kodade/biomech-war"
ROOT = Path(__file__).resolve().parents[1]
STATE = Path.home() / "Library/Application Support/BioMech War Docs"
CONTENT = ["docs", "web", "assets/brand", "assets/fonts", "CHANGELOG.md",
           "scripts/game_config.gd"]
# The scheduled job runs only locally installed tooling. A docs release cannot
# change the Cloudflare target, room service, or MkDocs plugins on the Air.
PINNED = ["relay-server/worker.js", "relay-server/wrangler.toml", "mkdocs.yml",
          "scripts/build_site.sh", "scripts/site_release.py", "scripts/check_site.sh"]


def run(*args, **kwargs):
    result = subprocess.run(args, check=True, timeout=300, **kwargs)
    return result.stdout


def version(tag):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError(f"Expected a stable desktop tag, got {tag!r}")
    return tuple(map(int, tag[1:].split(".")))


def latest():
    data = json.loads(run("curl", "-fsSL", "--max-time", "30",
                          f"https://api.github.com/repos/{REPO}/releases/latest",
                          stdout=subprocess.PIPE))
    tag = data["tag_name"]
    version(tag)
    if data["draft"] or data["prerelease"]:
        raise ValueError("Refusing to deploy a draft or prerelease")
    return tag


def snapshot(tag, use_main, dest):
    cache = STATE / "source.git"
    if not cache.exists():
        run("git", "init", "--bare", "--quiet", cache)
    git = ["git", "--git-dir", cache]
    run(*git, "fetch", "--quiet", "--no-tags", f"https://github.com/{REPO}.git",
        "refs/heads/main:refs/heads/main", f"refs/tags/{tag}:refs/tags/{tag}")
    run(*git, "merge-base", "--is-ancestor", tag, "main")
    ref = "main" if use_main else tag
    sha = run(*git, "rev-parse", ref + "^{commit}", stdout=subprocess.PIPE).decode().strip()
    print(f"Building {tag} from {sha}", flush=True)
    paths = [*CONTENT, *PINNED]
    entries = run(*git, "ls-tree", "-r", "-z", sha, "--", *paths, stdout=subprocess.PIPE)
    if any(not entry.startswith((b"100644 ", b"100755 ")) for entry in entries.split(b"\0") if entry):
        raise ValueError("Unexpected link or submodule in site sources")
    archive = dest / "source.tar"
    run(*git, "archive", "-o", archive, sha, "--", *paths)
    run("tar", "-xf", archive, "-C", dest)
    for name in PINNED:
        if (dest / name).read_bytes() != (ROOT / name).read_bytes():
            raise ValueError(f"{name} changed. Review and reinstall the site agent on Air.")
    return sha


def validate_source(source, tag):
    config = (source / "scripts/game_config.gd").read_text()
    if f'const APP_VERSION: String = "{tag[1:]}"' not in config.splitlines():
        raise ValueError(f"Game version does not match {tag}")
    if latest_tag(source / "CHANGELOG.md") != tag:
        raise ValueError(f"Changelog does not match {tag}")
    if (source / "CHANGELOG.md").read_bytes() != (source / "docs/CHANGELOG.md").read_bytes():
        raise ValueError("Changelogs differ")


def publish(use_main=False, dry_run=False):
    tag = latest()
    marker = STATE / "deployed"
    if marker.exists():
        previous = marker.read_text().split()[0]
        if version(tag) < version(previous):
            raise ValueError(f"Refusing downgrade from {previous} to {tag}")
        if tag == previous and not use_main and not dry_run:
            return
    print(datetime.now().isoformat(), tag, flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(tmp)
        sha = snapshot(tag, use_main, source)
        validate_source(source, tag)
        run("bash", "scripts/build_site.sh", cwd=source)
        worker = source / "relay-server"
        (worker / "public/site-revision.txt").write_text(f"{tag} {sha}\n")
        # Air's old ~/.wrangler shadows the active login. Select the existing
        # macOS config only for Wrangler, without copying credentials.
        home = source / "home"
        home.mkdir()
        (home / ".wrangler").symlink_to(Path.home() / "Library/Preferences/.wrangler")
        env = dict(os.environ, HOME=str(home), WRANGLER_SEND_METRICS="false", CI="true")
        run("wrangler", "deploy", "--dry-run", cwd=worker, env=env)
        if dry_run:
            return
        if latest() != tag:
            raise ValueError("A new release appeared during the build. Retry on next run.")
        run("wrangler", "deploy", "--keep-vars", cwd=worker, env=env)
        for attempt in range(3):
            try:
                run("bash", "scripts/check_site.sh", cwd=source, env=dict(os.environ, SITE_COMMIT=sha))
                break
            except subprocess.CalledProcessError:
                if attempt == 2:
                    raise
                time.sleep(10)
        temp = marker.with_suffix(".tmp")
        temp.write_text(f"{tag} {sha}\n")
        temp.replace(marker)
        print(f"Verified {tag} from {sha}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--main", action="store_true", help="Refresh docs from main for the current release")
    parser.add_argument("--dry-run", action="store_true", help="Build and validate without publishing")
    options = parser.parse_args()
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (STATE / "lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        publish(options.main, options.dry_run)
