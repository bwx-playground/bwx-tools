"""Catch AI configuration that an agent would silently ignore or misread."""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
SKILLS = sorted((ROOT / ".agents/skills").glob("*"))


def frontmatter(path):
    """Read single-line `key: value` frontmatter, the only form used here."""
    match = re.match(r"---\n(.*?)\n---\n", path.read_text(), flags=re.DOTALL)
    if not match:
        raise AssertionError(f"{path} has no frontmatter")
    return dict(re.findall(r"^([\w-]+): *(.+)$", match[1], flags=re.MULTILINE))


class AiConfigTest(unittest.TestCase):
    def test_claude_md_imports_agents_md(self):
        self.assertIn("@AGENTS.md", (ROOT / "CLAUDE.md").read_text().splitlines())

    def test_agents_md_stays_short(self):
        # Claude Code's docs suggest under 200 lines; it is read in every session.
        self.assertLess(len((ROOT / "AGENTS.md").read_text().splitlines()), 200)

    def test_skills_follow_the_specification(self):
        for skill in SKILLS:
            with self.subTest(skill=skill.name):
                meta = frontmatter(skill / "SKILL.md")
                self.assertEqual(meta["name"], skill.name)
                self.assertRegex(skill.name, r"^(?=.{1,64}$)[a-z0-9]+(-[a-z0-9]+)*$")
                self.assertLessEqual(len(meta["description"]), 1024)

    def test_claude_code_sees_every_skill(self):
        # A real folder is a personal skill that is not committed.
        links = sorted(p for p in (ROOT / ".claude/skills").glob("*") if p.is_symlink())
        self.assertEqual([p.resolve() for p in links], [p.resolve() for p in SKILLS])

    def test_hook_scripts_named_in_settings_exist(self):
        settings = json.loads((ROOT / ".claude/settings.json").read_text())
        for group in settings.get("hooks", {}).get("PreToolUse", []):
            for hook in group["hooks"]:
                script = hook["args"][0].replace("${CLAUDE_PROJECT_DIR}", str(ROOT))
                self.assertTrue(Path(script).is_file(), script)

    def test_relative_links_in_markdown_resolve(self):
        for page in ROOT.rglob("*.md"):
            for target in re.findall(r"\]\((?!https?:|#)([^)#]+)", page.read_text()):
                with self.subTest(page=str(page.relative_to(ROOT)), target=target):
                    self.assertTrue((page.parent / target).exists())


if __name__ == "__main__":
    unittest.main()
