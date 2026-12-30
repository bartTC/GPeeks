"""Run just release test: what Tools/release.py makes of a changelog and Info.plist."""

import datetime as dt
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
TODAY = dt.datetime.now().astimezone().date().isoformat()

PLIST = """<plist version="1.0">
<dict>
    <key>CFBundleShortVersionString</key><string>{version}</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>GPeeksReaderLevel</key><integer>2</integer>
    <key>GPeeksWriterLevel</key><integer>3</integer>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
"""

# Nothing released yet: a summary, then two entries, the first wrapped over two lines.
FIRST = """# Changelog

What is new in GPeeks.

## Mac

### [Unreleased]

The first release.

- [2026-12-20] Added the route on a map, with kilometre or
  mile markers.
- [2026-12-19] Added German.

## Companion

- [2026-12-18] Added the timeline.

## Skill

- [2026-12-17] Added the last shop to reports.

[unreleased]: https://github.com/bartTC/GPeeks/commits/main
"""

# 1.0 is out, from before the entries had dates, and one fix waits under Unreleased.
SECOND = """# Changelog

## Mac

### [Unreleased]

Tracks open in every
case.

- [2026-12-22] Fixed opening a track without heights.

### [1.0] - 2026-12-21

The first release.

- The route on a map.

## Companion

- [2026-12-18] Added the timeline.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD
"""


def folder(root: Path, changelog: str, version: str = "0.1") -> Path:
    """Write a CHANGELOG.md and an Info.plist into the folder and return it."""
    (root / "CHANGELOG.md").write_text(changelog)
    (root / "Info.plist").write_text(PLIST.format(version=version))
    return root


def run_script(root: Path, *arguments: str) -> subprocess.CompletedProcess[str]:
    """Run Tools/release.py with the folder as ROOT and return its result."""
    return subprocess.run(
        [sys.executable, "-I", ROOT / "Tools/release.py", *arguments],
        env={**os.environ, "ROOT": str(root)},
        capture_output=True,
        text=True,
        check=False,
    )


@pytest.mark.parametrize("level", ["0", "1000000000", "-1"])
def test_release_requires_valid_gpx_support_levels(tmp_path: Path, level: str) -> None:
    """Refuse a release whose GPX support levels are out of range."""
    root = folder(tmp_path, SECOND, version="1.0")
    path = root / "Info.plist"
    path.write_text(
        path.read_text().replace("<integer>2</integer>", f"<integer>{level}</integer>")
    )
    result = run_script(root, "notes", "1.0")
    assert result.returncode != 0
    assert "GPX support levels" in result.stderr


def test_the_first_release_takes_what_was_unreleased(tmp_path: Path) -> None:
    """Move the entries under Unreleased into a new section for the version."""
    root = folder(tmp_path, FIRST)
    assert run_script(root, "cut", "1.0").returncode == 0
    assert (root / "CHANGELOG.md").read_text() == FIRST.replace(
        "### [Unreleased]\n", f"### [Unreleased]\n\n### [1.0] - {TODAY}\n"
    ).replace(
        "[unreleased]: https://github.com/bartTC/GPeeks/commits/main\n",
        "[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0\n"
        "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD\n",
    )


def test_a_release_writes_its_version_into_info_plist_and_nothing_else(
    tmp_path: Path,
) -> None:
    """Write the version into Info.plist and change nothing else there."""
    root = folder(tmp_path, FIRST)
    run_script(root, "cut", "1.0")
    assert (root / "Info.plist").read_text() == PLIST.format(version="1.0")
    assert run_script(root, "version").stdout == "1.0\n"


def test_a_later_release_is_compared_with_the_one_before(tmp_path: Path) -> None:
    """Compare a later release with the previous tag in the links at the bottom."""
    root = folder(tmp_path, SECOND, version="1.0")
    assert run_script(root, "cut", "1.0.1").returncode == 0
    assert (root / "CHANGELOG.md").read_text() == SECOND.replace(
        "### [Unreleased]\n", f"### [Unreleased]\n\n### [1.0.1] - {TODAY}\n"
    ).replace(
        "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD\n",
        "[1.0.1]: https://github.com/bartTC/GPeeks/compare/v1.0...v1.0.1\n"
        "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0.1...HEAD\n",
    )


@pytest.mark.parametrize(
    ("changelog", "version", "message"),
    [
        (SECOND, "1.0", "has a section [1.0] already"),
        (
            SECOND.replace(
                "- [2026-12-22] Fixed opening a track without heights.\n", ""
            ),
            "1.1",
            "nothing under [Unreleased]",
        ),
        (
            SECOND.replace("Tracks open in every\ncase.\n\n", ""),
            "1.1",
            "no summary above its list",
        ),
        (FIRST, "v1.0", "two or three numbers"),
        (FIRST, "1", "two or three numbers"),
    ],
    ids=["released", "no changes", "no summary", "v before the version", "one number"],
)
def test_nothing_is_released_twice_or_empty_or_without_a_version(
    tmp_path: Path, changelog: str, version: str, message: str
) -> None:
    """Refuse a cut that repeats a release, has no changes or has a bad version, and change nothing."""
    root = folder(tmp_path, changelog)
    result = run_script(root, "cut", version)
    assert result.returncode == 1
    assert message in result.stderr
    assert (root / "CHANGELOG.md").read_text() == changelog
    assert (root / "Info.plist").read_text() == PLIST.format(version="0.1")


def test_the_page_of_a_release_says_how_to_install_and_lists_that_version_only(
    tmp_path: Path,
) -> None:
    """Print the release page with the install instructions and that version's changes."""
    root = folder(tmp_path, FIRST)
    run_script(root, "cut", "1.0")
    result = run_script(root, "notes", "1.0")
    assert result.returncode == 0, result.stderr
    assert (
        result.stdout
        == """Download **GPeeks.dmg** from “Assets” at the end of this page, open it and drag GPeeks into \
your Applications folder. GPeeks runs on macOS 14 or later, on Apple silicon and Intel.

GPeeks uses Apple Maps by default. See [Privacy Policy](https://gpeeks.app/go/privacy) for details.

<!-- gpeeks-update {"minimumMacOS":"14.0","reader":2,"writer":3} -->

## Changelog

The first release.

### All changes in detail

- Added the route on a map, with kilometre or mile markers.
- Added German.
"""
    )


def test_the_page_lists_changes_without_blank_lines_between_them(
    tmp_path: Path,
) -> None:
    """List the changes of a release one after another, without blank lines between them."""
    spaced = FIRST.replace(
        "mile markers.\n- ", "mile markers.\n\n- [2026-12-20] Added stages.\n\n- "
    )
    root = folder(tmp_path, spaced)
    run_script(root, "cut", "1.0")
    text = run_script(root, "notes", "1.0").stdout
    assert (
        text.split("### All changes in detail\n\n")[1]
        == "- Added the route on a map, with kilometre or mile markers.\n- Added stages.\n- Added German.\n"
    )


def test_the_page_groups_changes_by_kind_and_keeps_their_order_within_it(
    tmp_path: Path,
) -> None:
    """Group the changes of a release by kind and keep their order within each group."""
    changes = [
        "Fixed reversed loops.",
        "Removed the old export.",
        "Added stages.",
        "Fixed the search.",
        "The route on a map.",
        "Changed the default map.",
        "Improved the profile.",
        "Added German.",
    ]
    entries = "\n\n".join(f"- [2026-12-22] {change}" for change in changes)
    root = folder(
        tmp_path,
        SECOND.replace(
            "- [2026-12-22] Fixed opening a track without heights.", entries
        ),
    )
    run_script(root, "cut", "1.1")
    text = run_script(root, "notes", "1.1").stdout
    assert (
        text.split("### All changes in detail\n\n")[1]
        == """- Added stages.
- Added German.
- Improved the profile.
- Changed the default map.
- Removed the old export.
- Fixed reversed loops.
- Fixed the search.
- The route on a map.
"""
    )
    # The changelog keeps the order of the dates.
    assert entries in (root / "CHANGELOG.md").read_text()


def test_the_page_of_a_later_release_leaves_out_the_one_before(tmp_path: Path) -> None:
    """Leave the changes of earlier releases out of the page of a later release."""
    root = folder(tmp_path, SECOND, version="1.0")
    run_script(root, "cut", "1.0.1")
    text = run_script(root, "notes", "1.0.1").stdout
    assert (
        text.split("## Changelog\n\n")[1]
        == "Tracks open in every case.\n\n### All changes in detail\n\n- Fixed opening a track without heights.\n"
    )


def test_a_release_from_before_the_entries_had_dates_has_its_page(
    tmp_path: Path,
) -> None:
    """Print the page of a release whose changelog entries have no dates."""
    result = run_script(folder(tmp_path, SECOND, version="1.0"), "notes", "1.0")
    assert result.returncode == 0, result.stderr
    assert (
        result.stdout.split("## Changelog\n\n")[1]
        == "The first release.\n\n### All changes in detail\n\n- The route on a map.\n"
    )


def test_the_page_of_a_preview_lists_what_is_unreleased_and_nothing_released(
    tmp_path: Path,
) -> None:
    """List the unreleased changes by kind and without dates, and none of an earlier release."""
    entries = "- [2026-12-23] Fixed the search.\n- [2026-12-22] Added stages."
    root = folder(
        tmp_path,
        SECOND.replace(
            "- [2026-12-22] Fixed opening a track without heights.", entries
        ),
        version="1.0",
    )
    result = run_script(root, "preview")
    assert result.returncode == 0, result.stderr
    assert (
        result.stdout.split("## Changes since GPeeks 1.0\n\n")[1]
        == "Tracks open in every case.\n\n- Added stages.\n- Fixed the search.\n"
    )
    # Above the changes stands what the page of a release opens with, and nothing more.
    released = run_script(root, "notes", "1.0").stdout
    assert (
        result.stdout.split("## Changes")[0] == released.split("<!-- gpeeks-update")[0]
    )
    # The website reads this comment from releases; a preview is none.
    assert "gpeeks-update" not in result.stdout


def test_the_page_of_a_preview_links_to_the_privacy_policy(tmp_path: Path) -> None:
    """Link to the privacy policy above the changes, as the page of a release does."""
    root = folder(tmp_path, SECOND, version="1.0")
    result = run_script(root, "preview")
    assert result.returncode == 0, result.stderr
    assert "(https://gpeeks.app/go/privacy)" in result.stdout.split("## Changes")[0]


def test_a_preview_with_nothing_unreleased_still_has_its_page(tmp_path: Path) -> None:
    """Print the page of a preview where the changelog has no unreleased entry."""
    root = folder(tmp_path, FIRST)
    run_script(root, "cut", "1.0")
    result = run_script(root, "preview")
    assert result.returncode == 0, result.stderr
    assert "\n- " not in result.stdout


def test_a_tag_without_its_changelog_or_its_version_makes_no_page(
    tmp_path: Path, subtests: pytest.Subtests
) -> None:
    """Print no page and fail for a tag whose changelog section or version is missing."""
    cut = folder(tmp_path, FIRST)
    run_script(cut, "cut", "1.0")
    released = (cut / "CHANGELOG.md").read_text()
    cases = [
        # The changelog was not brought up to date before the tag.
        (FIRST, "1.0", "1.0", "no section [1.0]"),
        # The section is there, Info.plist still has the version before.
        (released, "0.1", "1.0", "Info.plist has the version 0.1, not 1.0"),
        # A heading with nothing below it.
        (
            SECOND.replace("- The route on a map.\n", ""),
            "1.0",
            "1.0",
            "has no entry",
        ),
        # What is unreleased is never the text of a release.
        (FIRST, "0.1", "Unreleased", "two or three numbers"),
    ]
    for changelog, plist, version, message in cases:
        with subtests.test(message=message):
            result = run_script(
                folder(tmp_path, changelog, version=plist), "notes", version
            )
            assert result.returncode == 1
            assert result.stdout == ""
            assert message in result.stderr
