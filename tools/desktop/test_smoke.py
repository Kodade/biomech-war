"""Offline checks for the Windows launch and release gate. No game or GitHub access."""

import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest
from unittest.mock import patch

import smoke


class DesktopSmoke(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.folder = Path(scratch.name)

    def test_windows_native_launches_both_modes(self):
        sha = "a" * 40
        with patch.object(smoke.sys, "platform", "win32"), \
                patch.object(smoke.sys, "argv", ["smoke.py", "dist", sha]), \
                patch.object(smoke.tempfile, "tempdir", str(self.folder)), \
                patch.object(smoke.shutil, "unpack_archive"), \
                patch.object(smoke, "check_content") as content, \
                patch.object(smoke, "game") as game:
            smoke.main()
        self.assertEqual(content.call_args.args[1], sha)
        self.assertEqual([call.kwargs["menu_mode"] for call in game.call_args_list],
                         ["default", "legacy"])
        for call in game.call_args_list:
            self.assertEqual(call.args[2].name, "BioMechWar.exe")

    def test_startup(self):
        banner = "Godot Engine v4.7.2.stable.official\n"
        loaded = banner + smoke.MENU + "\n"
        ready = "DESKTOP_SMOKE menu_ready mode=LEGACY"
        wrong = "DESKTOP_SMOKE menu_ready mode=REALISM"
        for case, status, text in [
            ("ok", 0, loaded + ready),
            ("early", 0, loaded),
            ("partial", 0, loaded + ready[:-1]),
            ("fake", 0, loaded + "echo " + ready),
            ("wrong", 0, loaded + wrong),
            ("mixed", 0, loaded + wrong + "\n" + ready),
            ("exit", 1, loaded + ready + "\n" + "x" * 8000 + "last line"),
            ("error", 0, loaded + ready + "\nSCRIPT ERROR: failed"),
            ("warning", 0, loaded + ready + "\nWARNING: unexpected"),
        ]:
            def launch(command, *, cwd, env, timeout, **kwargs):
                self.assertEqual(timeout, 65)
                self.assertEqual(env["APPDATA"], str(cwd))
                self.assertNotIn("GITHUB_TOKEN", env)
                self.assertEqual(command[-3:], ["--", "--desktop-smoke", "--legacy-presentation"])
                Path(command[command.index("--log-file") + 1]).write_text(text)
                return subprocess.CompletedProcess(command, status)

            with self.subTest(case=case), patch("subprocess.run", launch):
                args = (self.folder, case, "BioMechWar.exe")
                if case == "ok":
                    smoke.game(*args, menu_mode="legacy")
                else:
                    with self.assertRaises(RuntimeError) as caught:
                        smoke.game(*args, menu_mode="legacy")

                    if case == "exit":
                        self.assertIn("last line", str(caught.exception))
                        self.assertLess(len(str(caught.exception)), 2000)

    def test_release_gate(self):
        workflow = (smoke.ROOT / ".github/workflows/release-desktop.yml").read_text()
        job, publish = workflow.split("\n  smoke-windows:\n")[1].split("\n  publish-release:\n")
        self.assertIn("smoke-windows", publish.splitlines()[0])
        self.assertIn("sign-notarize-macos", publish.splitlines()[0])
        self.assertIn("sign-windows", publish.splitlines()[0])
        self.assertIn("contents: read", job)
        self.assertNotIn("secrets.", job)
        self.assertIn("needs.export-desktop.outputs.manifest_sha", job)
        self.assertIn("needs.export-desktop.outputs.target_sha", job)
        body = textwrap.dedent(job.split("run: |\n")[1].split("\n      - name:")[0])

        archive = self.folder / "BioMechWar-Windows.zip"
        manifest = self.folder / "checksums.sha256"
        archive.write_bytes(b"fixture")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        manifest.write_bytes(f"{digest}  {archive.name}\n".encode())
        pin = hashlib.sha256(manifest.read_bytes()).hexdigest()

        def verify():
            return subprocess.run(["bash", "-c", body], cwd=self.folder, capture_output=True,
                                  timeout=10, env=dict(os.environ, MANIFEST_SHA=pin)).returncode

        self.assertEqual(verify(), 0)
        archive.write_bytes(b"changed")
        self.assertNotEqual(verify(), 0)
        manifest.write_bytes(f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n".encode())
        self.assertNotEqual(verify(), 0)
        manifest.write_text("")
        pin = hashlib.sha256(b"").hexdigest()
        self.assertNotEqual(verify(), 0)


if __name__ == "__main__":
    unittest.main()
