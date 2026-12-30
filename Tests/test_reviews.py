"""Run the summary tool of Tools/Reviews on articles in a temporary folder."""

import os
import subprocess
from pathlib import Path
from typing import TYPE_CHECKING

import pytest

if TYPE_CHECKING:
    from collections.abc import Iterable, Sequence

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "Tools/Reviews/docs-summary.mjs"

ARTICLE = "# Surface\n\nGPeeks shows the surface along the route.\n\n## How wrong it can be\n\n---\n\nText.\n"
ONE = "How GPeeks finds the surface along a route and where the result can be wrong."
TWO = ONE + "\n\nThe effect of the surface on speed has an article of its own.\n"


# The summary tool, which writes the summary into an article's front matter


def write(path: Path, text: str) -> Path:
    """Write text to the file and return its path."""
    path.write_text(text)
    return path


def tool(*args: str | Path, status: int = 0) -> str:
    """Run the summary tool and return its stdout, or its stderr when it should fail."""
    result = subprocess.run(
        ["node", str(TOOL), *map(str, args)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == status, result.stdout + result.stderr
    return result.stderr if status else result.stdout


def test_article_without_frontmatter_gets_one_above_its_text(tmp_path: Path) -> None:
    """Write the summary as front matter above an article that has none."""
    article = write(tmp_path / "surface.md", ARTICLE)
    tool(article, write(tmp_path / "s.txt", ONE + "\n"))
    assert (
        article.read_text() == "---\nsummary: >-\n"
        "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
        "---\n\n" + ARTICLE
    )


def test_second_paragraph_follows_an_empty_line(tmp_path: Path) -> None:
    """Fold a second paragraph of the summary under an empty line."""
    article = write(tmp_path / "surface.md", ARTICLE)
    tool(article, write(tmp_path / "s.txt", TWO))
    assert (
        article.read_text() == "---\nsummary: >-\n"
        "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
        "\n"
        "  The effect of the surface on speed has an article of its own.\n"
        "---\n\n" + ARTICLE
    )


def test_other_fields_and_the_text_stay(tmp_path: Path) -> None:
    """Keep other front matter fields and the article text as they are."""
    front = "---\n# Checked by hand.\nverified: 2026-12-28\ntags: [device]\n---\n\n"
    article = write(tmp_path / "device.md", front + ARTICLE)
    tool(article, write(tmp_path / "s.txt", ONE))
    assert (
        article.read_text() == "---\n# Checked by hand.\nsummary: >-\n"
        "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
        "verified: 2026-12-28\ntags: [device]\n---\n\n" + ARTICLE
    )


def test_existing_summary_is_kept_without_replace(tmp_path: Path) -> None:
    """Keep an existing summary and fail without replace."""
    text = (
        "---\nsummary: >-\n  What the first summary says.\n\nverified: 2026-12-28\n---\n\n"
        + ARTICLE
    )
    article = write(tmp_path / "device.md", text)
    message = tool(article, write(tmp_path / "s.txt", ONE), status=1)
    assert "--replace" in message
    assert article.read_text() == text


def test_replace_changes_the_summary_alone(tmp_path: Path) -> None:
    """Replace only the summary when replace is given."""
    article = write(
        tmp_path / "device.md",
        "---\nsummary: >-\n  What the first summary says.\n\nverified: 2026-12-28\n---\n\n"
        + ARTICLE,
    )
    tool(article, write(tmp_path / "s.txt", ONE), "--replace")
    assert (
        article.read_text() == "---\nsummary: >-\n"
        "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
        "\nverified: 2026-12-28\n---\n\n" + ARTICLE
    )


def test_long_text_wraps_at_80_columns_and_loses_no_word(tmp_path: Path) -> None:
    """Wrap a long summary at 80 columns without losing a word."""
    words = (
        'Which waypoints a cycling computer shows, with colons: quotes "as typed" and it\'s # signs, '
        * 6
    ).split()
    text = " ".join(words[:80])
    article = write(tmp_path / "long.md", ARTICLE)
    assert "80 words" in tool(article, write(tmp_path / "s.txt", text))
    front = article.read_text().split("---\n")[1].splitlines()
    assert front[0] == "summary: >-"
    assert len(front) > 5
    for line in front[1:]:
        assert len(line) <= 80, line
        assert line.startswith("  "), line
    assert " ".join(line.strip() for line in front[1:]) == text


@pytest.mark.parametrize(
    "text",
    [
        pytest.param(text, id=name)
        for name, text in {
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
        }.items()
    ],
)
def test_text_that_is_no_summary_is_refused_and_nothing_written(
    tmp_path: Path, text: str
) -> None:
    """Refuse text that is no summary and leave the article unchanged."""
    article = write(tmp_path / "surface.md", ARTICLE)
    tool(article, write(tmp_path / "s.txt", text), status=1)
    assert article.read_text() == ARTICLE


@pytest.mark.parametrize(
    "field",
    [
        pytest.param(field, id=name)
        for name, field in {
            "plain": "summary: What the article says: all of it.",
            "double quotes": 'summary: "What the article says: all of it."',
            "folded": "summary: >\n    What the article\n    says: all of it.",
            "literal, with a field after it": "summary: |-\n  What the article says.\nverified: 2026-12-28",
        }.items()
    ],
)
def test_summary_typed_by_hand_counts_as_one(tmp_path: Path, field: str) -> None:
    """Count a summary typed by hand in any YAML form as an existing one."""
    text = "---\n" + field + "\n---\n\n" + ARTICLE
    article = write(tmp_path / "typed.md", text)
    tool(article, write(tmp_path / "s.txt", ONE), status=1)
    assert article.read_text() == text


def test_field_without_text_is_filled(tmp_path: Path) -> None:
    """Fill an empty summary field in place."""
    article = write(
        tmp_path / "empty.md", "---\nsummary:\nverified: 2026-12-28\n---\n\n" + ARTICLE
    )
    tool(article, write(tmp_path / "s.txt", ONE))
    assert (
        article.read_text() == "---\nsummary: >-\n"
        "  How GPeeks finds the surface along a route and where the result can be wrong.\n"
        "verified: 2026-12-28\n---\n\n" + ARTICLE
    )


def test_guide_and_broken_frontmatter_are_refused(tmp_path: Path) -> None:
    """Refuse a guide file and broken front matter and leave them unchanged."""
    source = write(tmp_path / "s.txt", ONE)
    guide = write(tmp_path / "AGENTS.md", "# Guide\n")
    assert "not an article" in tool(guide, source, status=1)
    assert guide.read_text() == "# Guide\n"
    broken = write(tmp_path / "broken.md", "---\nverified: 2026-12-28\n\n# Title\n")
    assert "closing line" in tool(broken, source, status=1)


# The commands that start a run, with a stand-in for Claude Code on PATH


@pytest.fixture
def called(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """Put a stand-in for Claude Code first on PATH and return the file it writes its arguments to."""
    called = tmp_path / "called"
    claude = tmp_path / "bin/claude"
    claude.parent.mkdir()
    claude.write_text(f'#!/bin/sh\nprintf "%s\\0" "$@" > "{called}"\n')
    claude.chmod(0o755)
    monkeypatch.setenv("PATH", f"{claude.parent}{os.pathsep}{os.environ['PATH']}")
    return called


@pytest.fixture
def articles(tmp_path: Path) -> list[Path]:
    """Return two articles in the test folder."""
    articles = [tmp_path / "companion.md", tmp_path / "surface.md"]
    for article in articles:
        article.write_text(ARTICLE)
    return articles


def start(command: str, *args: str | Path) -> subprocess.CompletedProcess[str]:
    """Run a recipe of this repository."""
    return subprocess.run(
        ["just", "repo", command, *map(str, args)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )


def started_with(called: Path, command: str, *args: str | Path) -> str:
    """Return the one argument that Claude Code is started with."""
    called.unlink(missing_ok=True)
    result = start(command, *args)
    assert result.returncode == 0, result.stderr
    arguments = called.read_text().split("\0")[:-1]
    assert len(arguments) == 1, arguments
    return arguments[0]


def refused(called: Path, command: str, cases: Iterable[Sequence[str | Path]]) -> None:
    """Refuse each argument list: the recipe fails and starts nothing."""
    for args in cases:
        assert start(command, *args).returncode != 0, args
        assert not called.exists(), args


@pytest.mark.parametrize("command", ["summarise-docs", "review-docs"])
def test_guide_among_the_articles_is_left_out(
    tmp_path: Path, called: Path, articles: list[Path], command: str
) -> None:
    """Leave a guide file out of the prompts and refuse it when it is the only article."""
    guide = tmp_path / "AGENTS.md"
    guide.write_text("# Guide\n")
    prompt = started_with(called, command, guide, *articles)
    assert "AGENTS.md" not in prompt
    for article in articles:
        assert str(article) in prompt
    called.unlink()
    refused(called, command, ([guide],))


def test_summaries_start_with_the_articles_in_one_prompt(
    called: Path, articles: list[Path]
) -> None:
    """Put every article into one summary prompt, without a replace instruction."""
    prompt = started_with(called, "summarise-docs", *articles)
    assert "Tools/Reviews/docs-summarise.md" in prompt
    for article in articles:
        assert str(article) in prompt
    assert "replace" not in prompt.lower()


def test_replace_is_passed_on(called: Path, articles: list[Path]) -> None:
    """Add a replace instruction to the summary prompt and no article."""
    without = started_with(called, "summarise-docs", *articles)
    added = started_with(called, "summarise-docs", "--replace", *articles).removeprefix(
        without
    )
    assert str(articles[0]) not in added
    assert "replace" in added.lower()


def test_no_summaries_start_without_an_article(
    tmp_path: Path, called: Path, articles: list[Path]
) -> None:
    """Refuse to start a summary run without an article."""
    refused(
        called,
        "summarise-docs",
        (
            [],
            ["--replace"],
            [tmp_path / "missing.md"],
            [articles[0], "--all"],
        ),
    )


def test_review_starts_with_the_articles_in_one_prompt(
    called: Path, articles: list[Path]
) -> None:
    """Put every article into one review prompt."""
    prompt = started_with(called, "review-docs", *articles)
    assert "Tools/Reviews/docs-review-and-rewrite.md" in prompt
    for article in articles:
        assert str(article) in prompt


def test_folder_for_the_pages_is_passed_on(
    tmp_path: Path, called: Path, articles: list[Path]
) -> None:
    """Add the output folder to the review prompt and no article."""
    pages = tmp_path / "pages"
    without = started_with(called, "review-docs", *articles)
    added = started_with(
        called, "review-docs", articles[0], "--out", pages, articles[1]
    ).removeprefix(without)
    assert str(articles[0]) not in added
    assert str(pages) in added


def test_no_review_starts_without_an_article(
    tmp_path: Path, called: Path, articles: list[Path]
) -> None:
    """Refuse to start a review run without an article."""
    pages = tmp_path / "pages"
    refused(
        called,
        "review-docs",
        (
            [],
            ["--out", pages],
            [articles[0], "--out"],
            [tmp_path / "missing.md"],
            [articles[0], "--replace"],
        ),
    )
