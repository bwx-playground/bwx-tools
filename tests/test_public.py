"""This repository is public: catch private data before it is pushed. It finds only known patterns."""

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
PRIVATE = {
    "a local path": r"/(?:Users|home)/[A-Za-z0-9_]",
    "a home network address": r"\b192\.168\.\d+\.\d+",
    "a private key": r"-----BEGIN [A-Z ]*PRIVATE KEY",
    "an AWS key": r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b",
    "a GitHub token": r"\b(?:gh[pousr]_|github_pat_)[A-Za-z0-9_]{20,}",
    "a Vault token": r"\bhvs\.[A-Za-z0-9_-]{20,}",
}


def find_private(text):
    return [name for name, pattern in PRIVATE.items() if re.search(pattern, text)]


class PublicTest(unittest.TestCase):
    def test_no_private_data_is_committed(self):
        command = ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
        names = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=True).stdout.split("\0")
        for name in filter(None, names):
            path = ROOT / name
            if path.is_file() and path != Path(__file__).resolve():
                with self.subTest(file=name):
                    self.assertEqual(find_private(path.read_text()), [])

    def test_the_patterns_find_something(self):
        self.assertEqual(find_private("alias x='/Users/me/x.sh'"), ["a local path"])
        self.assertEqual(find_private("192.168.1.5  nas"), ["a home network address"])
        self.assertEqual(find_private("token=ghp_" + "a" * 36), ["a GitHub token"])
        self.assertEqual(find_private("192.0.2.10  app.example, ~/path/to/tool"), [])

    def test_every_tool_is_in_the_readme(self):
        readme = (ROOT / "README.md").read_text()
        tools = {path.parent.name for path in ROOT.glob("*/*.sh")}
        self.assertTrue(tools)
        for tool in tools:
            with self.subTest(tool=tool):
                self.assertTrue((ROOT / tool / "README.md").is_file())
                self.assertIn(f"]({tool}/README.md)", readme)


if __name__ == "__main__":
    unittest.main()
