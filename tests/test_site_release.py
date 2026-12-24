"""Exercise the real git snapshot and docs build without publishing anything."""
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import publish_site as site


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.state = Path(tmp.name)
        self.marker = self.state / "deployed"
        state = patch.object(site, "STATE", self.state)
        state.start()
        self.addCleanup(state.stop)

    @staticmethod
    def fake_snapshot(tag, use_main, dest):
        (dest / "relay-server/public").mkdir(parents=True)
        return "abc"

    def test_copyright_holder(self):
        # A stale branch once restored a former name to these notices.
        found = 0
        for name in ("web/index.html", "mkdocs.yml", "README.md", "docs/LICENSING.md", "export_presets.cfg"):
            holders = re.findall(r"(?:©|&copy;) \d{4} ([^<\"*·]+)", (ROOT / name).read_text(encoding="utf-8"))
            self.assertTrue(holders, name)
            for holder in holders:
                self.assertRegex(holder.strip(), r"^ContractorKeith(\.( All rights reserved\.)?)?$", name)
            found += len(holders)
        self.assertEqual(found, 6)
        self.assertIn("**ContractorKeith** holds the copyright", (ROOT / "docs/LICENSING.md").read_text(encoding="utf-8"))

    def test_only_stable(self):
        for tag, draft, pre in [("v1.2.3-rc.1", False, False), ("v1.2.3", True, False),
                                ("v1.2.3", False, True), ("main", False, False)]:
            api = dict(tag_name=tag, draft=draft, prerelease=pre)
            with patch.object(site, "run", return_value=json.dumps(api)), self.assertRaises(ValueError):
                site.latest()

    def test_no_duplicate_or_downgrade(self):
        self.marker.write_text("v1.10.0 abc\n")
        with patch.object(site, "latest", side_effect=["v1.10.0", "v1.9.9"]), patch.object(site, "snapshot") as snapshot:
            site.publish()
            with self.assertRaises(ValueError):
                site.publish()
            snapshot.assert_not_called()

    def test_superseded_during_build(self):
        with patch.object(site, "latest", side_effect=["v1.2.3", "v1.2.4"]), \
             patch.object(site, "snapshot", self.fake_snapshot), patch.object(site, "validate_source"), \
             patch.object(site, "run") as command, self.assertRaisesRegex(ValueError, "new release"):
            site.publish()
        self.assertEqual(command.call_args.args, ("wrangler", "deploy", "--dry-run"))
        self.assertFalse(self.marker.exists())

    def test_failed_check_retries_before_recording(self):
        failure = subprocess.CalledProcessError(1, "check_site")
        with patch.object(site, "latest", return_value="v1.2.3"), \
             patch.object(site, "snapshot", self.fake_snapshot), patch.object(site, "validate_source"), \
             patch.object(site.time, "sleep"), patch.object(site, "run") as command:
            command.side_effect = [None, None, None, failure, failure, failure]
            with self.assertRaises(subprocess.CalledProcessError):
                site.publish()
            self.assertFalse(self.marker.exists())
            command.side_effect = None
            site.publish()
            self.assertEqual(command.call_args.args, ("bash", "scripts/check_site.sh"))
            self.assertEqual(self.marker.read_text(), "v1.2.3 abc\n")

    def test_future_release(self):
        # Only the repository URL is redirected to a temporary local fixture.
        repo = self.state / "fixture"
        for name in site.CONTENT + site.PINNED:
            path = ROOT / name
            (repo / name).parent.mkdir(parents=True, exist_ok=True)
            if path.is_dir():
                shutil.copytree(path, repo / name)
            else:
                shutil.copyfile(path, repo / name)
        (repo / "scripts/game_config.gd").write_text('const APP_VERSION: String = "8.1.2"\n')
        with self.assertRaisesRegex(ValueError, "Changelog"):
            site.validate_source(repo, "v8.1.2")
        for name in ["CHANGELOG.md", "docs/CHANGELOG.md"]:
            path = repo / name
            path.write_text("## [Unreleased]\n\n## [8.1.2] - 2030-03-04\n\nTest\n" + path.read_text())
        for args in [["init", "-q", "-b", "main"], ["add", "."],
                     ["-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                      "commit", "-qm", "fixture"], ["tag", "v8.1.2"]]:
            subprocess.run(["git", *args], cwd=repo, check=True)
        dest = self.state / "build"
        dest.mkdir()
        with patch.dict("os.environ", GIT_CONFIG_COUNT="1",
                        GIT_CONFIG_KEY_0=f"url.{repo}.insteadOf",
                        GIT_CONFIG_VALUE_0=f"https://github.com/{site.REPO}.git"):
            site.snapshot("v8.1.2", False, dest)
        site.validate_source(dest, "v8.1.2")
        subprocess.run(["bash", "scripts/build_site.sh"], cwd=dest, check=True)
        public = dest / "relay-server/public"
        landing = (public / "index.html").read_text()
        for asset in ("enforcer.webp", "bridge.webp", "squad.webp", "boss.webp",
                      "battle.webp", "hero.mp4", "gameplay.mp4"):
            self.assertIn(f'"media/{asset}"', landing)
            self.assertEqual((public / "media" / asset).stat().st_size,
                             (ROOT / "web/media" / asset).stat().st_size)
        self.assertIn('preload="none"', landing)
        self.assertNotIn('src="media/gameplay.mp4"', landing)
        self.assertIn('data-src="media/hero.mp4"', landing)
        self.assertIn('<video muted loop playsinline preload="none"', landing)
        headers = (public / "_headers").read_text()
        for video in ("hero.mp4", "gameplay.mp4"):
            size = (public / "media" / video).stat().st_size
            self.assertGreater(size, 0)
            self.assertLess(size, 25 * 1024 * 1024)
            self.assertIn(f"/media/{video}\n  X-Video-Bytes: {size}\n", headers)
        for name in ["index.html", "docs/index.html", "docs/guide/install/index.html",
                     "docs/guide/troubleshooting/index.html", "docs/search/search_index.json"]:
            html = (public / name).read_text()
            self.assertIn("v8.1.2", html)
            self.assertNotIn("{{ release_tag }}", html)


if __name__ == "__main__":
    unittest.main()
