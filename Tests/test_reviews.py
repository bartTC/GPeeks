"""Run the summary tool of Tools/Reviews on articles in a temporary folder."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "Tools/Reviews/docs-summary.mjs"

ARTICLE = "# Surface\n\nGPeeks shows the surface along the route.\n\n## How wrong it can be\n\n---\n\nText.\n"
ONE = "How GPeeks finds the surface along a route and where the result can be wrong."
TWO = ONE + "\n\nThe effect of the surface on speed has an article of its own.\n"


class SummaryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)

    def file(self, name, text):
        path = self.work / name
        path.write_text(text)
        return path

    def tool(self, *args, status=0):
        result = subprocess.run(
            ["node", str(TOOL), *map(str, args)], capture_output=True, text=True, timeout=30, check=False
        )
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result.stderr if status else result.stdout

    def test_article_without_frontmatter_gets_one_above_its_text(self):
        article = self.file("surface.md", ARTICLE)
        self.tool(article, self.file("s.txt", ONE + "\n"))
        self.assertEqual(
            article.read_text(),
            "---\nsummary: >-\n"
            "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
            "---\n\n" + ARTICLE,
        )

    def test_second_paragraph_follows_an_empty_line(self):
        article = self.file("surface.md", ARTICLE)
        self.tool(article, self.file("s.txt", TWO))
        self.assertEqual(
            article.read_text(),
            "---\nsummary: >-\n"
            "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
            "\n"
            "  The effect of the surface on speed has an article of its own.\n"
            "---\n\n" + ARTICLE,
        )

    def test_other_fields_and_the_text_stay(self):
        front = "---\n# Checked by hand.\nverified: 2026-12-28\ntags: [device]\n---\n\n"
        article = self.file("device.md", front + ARTICLE)
        self.tool(article, self.file("s.txt", ONE))
        self.assertEqual(
            article.read_text(),
            "---\n# Checked by hand.\nsummary: >-\n"
            "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
            "verified: 2026-12-28\ntags: [device]\n---\n\n" + ARTICLE,
        )

    def test_existing_summary_is_kept_without_replace(self):
        text = "---\nsummary: >-\n  What the first summary says.\n\nverified: 2026-12-28\n---\n\n" + ARTICLE
        article = self.file("device.md", text)
        message = self.tool(article, self.file("s.txt", ONE), status=1)
        self.assertIn("--replace", message)
        self.assertEqual(article.read_text(), text)

    def test_replace_changes_the_summary_alone(self):
        article = self.file(
            "device.md", "---\nsummary: >-\n  What the first summary says.\n\nverified: 2026-12-28\n---\n\n" + ARTICLE
        )
        self.tool(article, self.file("s.txt", ONE), "--replace")
        self.assertEqual(
            article.read_text(),
            "---\nsummary: >-\n"
            "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
            "\nverified: 2026-12-28\n---\n\n" + ARTICLE,
        )

    def test_long_text_wraps_at_80_columns_and_loses_no_word(self):
        words = ("Which waypoints a cycling computer shows, with colons: quotes \"as typed\" and it's # signs, " * 6).split()
        text = " ".join(words[:80])
        article = self.file("long.md", ARTICLE)
        self.assertIn("80 words", self.tool(article, self.file("s.txt", text)))
        front = article.read_text().split("---\n")[1].splitlines()
        self.assertEqual(front[0], "summary: >-")
        self.assertGreater(len(front), 5)
        for line in front[1:]:
            self.assertLessEqual(len(line), 80, line)
            self.assertTrue(line.startswith("  "), line)
        self.assertEqual(" ".join(line.strip() for line in front[1:]), text)

    def test_text_that_is_no_summary_is_refused_and_nothing_written(self):
        article = self.file("surface.md", ARTICLE)
        cases = {
            "empty": " \n\n",
            "three paragraphs": "What one says.\n\nWhat two says.\n\nWhat three says.\n",
            "81 words": " ".join(["word"] * 81),
            "code": "How GPeeks reads the `desc` of a waypoint.",
            "link": "How GPeeks reads [the file](file-format.md).",
            "address": "What https://gpeeks.app shows.",
            "tag": "How GPeeks reads the <desc> of a waypoint.",
            "bold": "How GPeeks reads **every** waypoint.",
            "emphasis": "How GPeeks reads *every* waypoint.",
            "heading": "## Surface\n\nHow GPeeks finds it.",
            "list": "- How GPeeks finds the surface.",
            "names the article": "This article describes the surface.",
        }
        for name, text in cases.items():
            with self.subTest(name):
                source = self.file("s.txt", text)
                self.tool(article, source, status=1)
                self.assertEqual(article.read_text(), ARTICLE)

    def test_summary_typed_by_hand_counts_as_one(self):
        forms = {
            "plain": "summary: What the article says: all of it.",
            "double quotes": 'summary: "What the article says: all of it."',
            "folded": "summary: >\n    What the article\n    says: all of it.",
            "literal, with a field after it": "summary: |-\n  What the article says.\nverified: 2026-12-28",
        }
        for name, field in forms.items():
            with self.subTest(name):
                text = "---\n" + field + "\n---\n\n" + ARTICLE
                article = self.file("typed.md", text)
                self.tool(article, self.file("s.txt", ONE), status=1)
                self.assertEqual(article.read_text(), text)

    def test_field_without_text_is_filled(self):
        article = self.file("empty.md", "---\nsummary:\nverified: 2026-12-28\n---\n\n" + ARTICLE)
        self.tool(article, self.file("s.txt", ONE))
        self.assertEqual(
            article.read_text(),
            "---\nsummary: >-\n"
            "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
            "verified: 2026-12-28\n---\n\n" + ARTICLE,
        )

    def test_guide_and_broken_frontmatter_are_refused(self):
        source = self.file("s.txt", ONE)
        guide = self.file("AGENTS.md", "# Guide\n")
        self.assertIn("not an article", self.tool(guide, source, status=1))
        self.assertEqual(guide.read_text(), "# Guide\n")
        broken = self.file("broken.md", "---\nverified: 2026-12-28\n\n# Title\n")
        self.assertIn("closing line", self.tool(broken, source, status=1))


class StartTests(unittest.TestCase):
    """The commands that start a run, with a stand-in for Claude Code on PATH."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        self.called = self.work / "called"
        claude = self.work / "bin/claude"
        claude.parent.mkdir()
        claude.write_text(f'#!/bin/sh\nprintf "%s\\0" "$@" > "{self.called}"\n')
        claude.chmod(0o755)
        self.articles = [self.work / "companion.md", self.work / "surface.md"]
        for article in self.articles:
            article.write_text(ARTICLE)

    def start(self, command, *args):
        return subprocess.run(
            ["just", "repo", command, *map(str, args)],
            cwd=ROOT,
            env={**os.environ, "PATH": f"{self.work / 'bin'}{os.pathsep}{os.environ['PATH']}"},
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )

    def prompt(self, command, *args):
        """The one argument Claude Code is started with."""
        self.called.unlink(missing_ok=True)
        result = self.start(command, *args)
        self.assertEqual(result.returncode, 0, result.stderr)
        arguments = self.called.read_text().split("\0")[:-1]
        self.assertEqual(len(arguments), 1, arguments)
        return arguments[0]

    def refused(self, command, cases):
        for args in cases:
            with self.subTest(args):
                self.assertNotEqual(self.start(command, *args).returncode, 0)
                self.assertFalse(self.called.exists())

    def test_guide_among_the_articles_is_left_out(self):
        guide = self.work / "AGENTS.md"
        guide.write_text("# Guide\n")
        for command in ("summarise-docs", "review-docs"):
            with self.subTest(command):
                prompt = self.prompt(command, guide, *self.articles)
                self.assertNotIn("AGENTS.md", prompt)
                for article in self.articles:
                    self.assertIn(str(article), prompt)
                self.called.unlink()
                self.refused(command, ([guide],))

    def test_summaries_start_with_the_articles_in_one_prompt(self):
        prompt = self.prompt("summarise-docs", *self.articles)
        self.assertIn("Tools/Reviews/docs-summarise.md", prompt)
        for article in self.articles:
            self.assertIn(str(article), prompt)
        self.assertNotIn("replace", prompt.lower())

    def test_replace_is_passed_on(self):
        without = self.prompt("summarise-docs", *self.articles)
        added = self.prompt("summarise-docs", "--replace", *self.articles).removeprefix(without)
        self.assertNotIn(str(self.articles[0]), added)
        self.assertIn("replace", added.lower())

    def test_no_summaries_start_without_an_article(self):
        self.refused(
            "summarise-docs",
            ([], ["--replace"], [self.work / "missing.md"], [self.articles[0], "--all"]),
        )

    def test_review_starts_with_the_articles_in_one_prompt(self):
        prompt = self.prompt("review-docs", *self.articles)
        self.assertIn("Tools/Reviews/docs-review-and-rewrite.md", prompt)
        for article in self.articles:
            self.assertIn(str(article), prompt)

    def test_folder_for_the_pages_is_passed_on(self):
        pages = self.work / "pages"
        without = self.prompt("review-docs", *self.articles)
        added = self.prompt("review-docs", self.articles[0], "--out", pages, self.articles[1]).removeprefix(without)
        self.assertNotIn(str(self.articles[0]), added)
        self.assertIn(str(pages), added)

    def test_no_review_starts_without_an_article(self):
        pages = self.work / "pages"
        self.refused(
            "review-docs",
            (
                [],
                ["--out", pages],
                [self.articles[0], "--out"],
                [self.work / "missing.md"],
                [self.articles[0], "--replace"],
            ),
        )


if __name__ == "__main__":
    unittest.main()
