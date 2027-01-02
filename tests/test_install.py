"""Behaviour of install.sh, with this folder as the download source and a temporary home."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
HEADER = "##--------------------------//bwx-tools"
TOOLS = sorted(path.parent.name for path in ROOT.glob("*/README.md"))


class InstallTest(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.home)
        self.env = {"PATH": os.environ["PATH"], "HOME": str(self.home)}
        self.rc = self.home / ".zshrc"
        self.rc.write_text("export A=1")  # No newline at the end.
        self.tool = self.home / ".local/share/bwx-tools/hosts-editor/hosts.sh"

    def run_install(self, *args, answer="y\n", url=f"file://{ROOT}"):
        command = ["bash", str(ROOT / "install.sh"), *args]
        env = {**self.env, "BWX_TOOLS_URL": url}
        return subprocess.run(command, input=answer, env=env, capture_output=True, text=True)

    def test_install_adds_the_tool_and_one_alias(self):
        for _ in range(2):  # The second run is an update.
            result = self.run_install("hosts-editor")
            self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.tool.read_text(), (ROOT / "hosts-editor/hosts.sh").read_text())
        *before, alias = self.rc.read_text().splitlines()
        self.assertEqual(before, ["export A=1", "", HEADER])
        self.assertTrue(alias.startswith("alias hosts='bash "), alias)

    def test_every_tool_works_through_its_alias(self):
        result = self.run_install("-y", *TOOLS)
        self.assertEqual(result.returncode, 0, result.stderr)
        for alias in ("awp", "hosts", "ssh_tunnel"):
            with self.subTest(alias=alias):
                script = f"shopt -s expand_aliases\n. {self.rc}\n{alias} --help\n"
                result = subprocess.run(["bash", "-c", script], capture_output=True, text=True, env=self.env)
                self.assertIn(f"Usage: {alias}", result.stdout, result.stderr)

    def test_no_answer_changes_nothing(self):
        for answer in ("", "n\n"):
            self.assertEqual(self.run_install("hosts-editor", answer=answer).returncode, 1)
        self.assertEqual(self.rc.read_text(), "export A=1")
        self.assertFalse(self.tool.exists())

    def test_an_alias_of_the_person_stays(self):
        self.rc.write_text("alias hosts='/my/own/hosts.sh'\n")
        self.assertEqual(self.run_install("hosts-editor").returncode, 0)
        self.assertEqual(self.rc.read_text(), "alias hosts='/my/own/hosts.sh'\n")

    def test_remove_goes_back(self):
        self.run_install("hosts-editor", "ssh-tunnel-resources")
        result = self.run_install("--remove", "hosts-editor")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.tool.parent.exists())
        self.assertNotIn("alias hosts=", self.rc.read_text())
        self.assertIn("alias ssh_tunnel=", self.rc.read_text())

    def test_all_aliases_stay_together_under_the_header(self):
        # The header is in the middle, with a line of the person below it, and an old alias is at another place.
        self.rc.write_text(f"alias old='x' # bwx-tools: hosts-editor\nexport A=1\n{HEADER}\nalias mine='y'\nexport B=2\n")
        self.run_install("ssh-tunnel-resources")
        self.run_install("hosts-editor")
        lines = self.rc.read_text().splitlines()
        self.assertEqual([line.split("=")[0] for line in lines],
                         ["export A", HEADER, "alias hosts", "alias ssh_tunnel", "alias mine", "export B"])
        before = self.rc.read_text()
        self.run_install("ssh-tunnel-resources")
        self.assertEqual(self.rc.read_text(), before)
        self.run_install("--remove", "hosts-editor", "ssh-tunnel-resources")
        self.assertEqual(self.rc.read_text(), f"export A=1\n{HEADER}\nalias mine='y'\nexport B=2\n")

    def test_the_header_goes_with_the_last_alias(self):
        self.run_install("hosts-editor")
        self.run_install("--remove", "hosts-editor")
        self.assertEqual(self.rc.read_text(), "export A=1\n\n")

    def test_a_linked_file_stays_a_link_and_the_copy_is_private(self):
        target = self.home / "dotfiles-zshrc"
        self.rc.rename(target)
        self.rc.symlink_to(target)
        self.run_install("hosts-editor")
        self.assertTrue(self.rc.is_symlink())
        self.assertIn("alias hosts=", target.read_text())
        copy = self.home / ".local/share/bwx-tools/zshrc.previous"
        self.assertEqual(copy.read_text(), "export A=1")
        self.assertEqual(copy.stat().st_mode & 0o077, 0)

    def test_a_bad_download_replaces_nothing(self):
        self.run_install("hosts-editor")
        before = self.tool.read_text()
        source = self.home / "source/hosts-editor"
        source.mkdir(parents=True)
        for content in ("<html>error</html>", "#!/usr/bin/env bash\nif true; then\n"):
            (source / "hosts.sh").write_text(content)
            self.assertEqual(self.run_install("hosts-editor", url=f"file://{source.parent}").returncode, 1)
        self.assertEqual(self.run_install("hosts-editor", url=f"file://{self.home}/nothing").returncode, 1)
        self.assertEqual(self.tool.read_text(), before)

    def test_an_unknown_tool_is_refused(self):
        self.assertEqual(self.run_install("-y", "../hosts-editor").returncode, 1)

    def test_every_tool_is_listed(self):
        out = self.run_install().stdout
        for tool in TOOLS:
            self.assertIn(tool, out)


if __name__ == "__main__":
    unittest.main()
