"""Run python3 Tests/test_release.py: what Tools/release.py makes of a changelog and Info.plist."""

import datetime as dt
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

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


class ReleaseTests(unittest.TestCase):
    """Test the cut, notes and version commands of Tools/release.py."""

    def folder(self, changelog: str, version: str = "0.1") -> Path:
        """Return a folder holding a CHANGELOG.md and an Info.plist."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        (root / "CHANGELOG.md").write_text(changelog)
        (root / "Info.plist").write_text(PLIST.format(version=version))
        return root

    def run_script(
        self, root: Path, *arguments: str
    ) -> subprocess.CompletedProcess[str]:
        """Run Tools/release.py with the folder as ROOT and return its result."""
        return subprocess.run(
            [sys.executable, "-I", ROOT / "Tools/release.py", *arguments],
            env={**os.environ, "ROOT": str(root)},
            capture_output=True,
            text=True,
            check=False,
        )

    def test_release_requires_valid_gpx_support_levels(self) -> None:
        """Refuse a release whose GPX support levels are out of range."""
        for level in ("0", "1000000000", "-1"):
            with self.subTest(level=level):
                root = self.folder(SECOND, version="1.0")
                path = root / "Info.plist"
                path.write_text(
                    path.read_text().replace(
                        "<integer>2</integer>", f"<integer>{level}</integer>"
                    )
                )
                result = self.run_script(root, "notes", "1.0")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("GPX support levels", result.stderr)

    def test_the_first_release_takes_what_was_unreleased(self) -> None:
        """Move the entries under Unreleased into a new section for the version."""
        root = self.folder(FIRST)
        self.assertEqual(self.run_script(root, "cut", "1.0").returncode, 0)
        self.assertEqual(
            (root / "CHANGELOG.md").read_text(),
            FIRST.replace(
                "### [Unreleased]\n", f"### [Unreleased]\n\n### [1.0] - {TODAY}\n"
            ).replace(
                "[unreleased]: https://github.com/bartTC/GPeeks/commits/main\n",
                "[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0\n"
                "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD\n",
            ),
        )

    def test_a_release_writes_its_version_into_info_plist_and_nothing_else(
        self,
    ) -> None:
        """Write the version into Info.plist and change nothing else there."""
        root = self.folder(FIRST)
        self.run_script(root, "cut", "1.0")
        self.assertEqual((root / "Info.plist").read_text(), PLIST.format(version="1.0"))
        self.assertEqual(self.run_script(root, "version").stdout, "1.0\n")

    def test_a_later_release_is_compared_with_the_one_before(self) -> None:
        """Compare a later release with the previous tag in the links at the bottom."""
        root = self.folder(SECOND, version="1.0")
        self.assertEqual(self.run_script(root, "cut", "1.0.1").returncode, 0)
        self.assertEqual(
            (root / "CHANGELOG.md").read_text(),
            SECOND.replace(
                "### [Unreleased]\n", f"### [Unreleased]\n\n### [1.0.1] - {TODAY}\n"
            ).replace(
                "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD\n",
                "[1.0.1]: https://github.com/bartTC/GPeeks/compare/v1.0...v1.0.1\n"
                "[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0.1...HEAD\n",
            ),
        )

    def test_nothing_is_released_twice_or_empty_or_without_a_version(self) -> None:
        """Refuse a cut that repeats a release, has no changes or has a bad version, and change nothing."""
        cases = [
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
        ]
        for changelog, version, message in cases:
            with self.subTest(version=version, message=message):
                root = self.folder(changelog)
                result = self.run_script(root, "cut", version)
                self.assertEqual(result.returncode, 1)
                self.assertIn(message, result.stderr)
                self.assertEqual((root / "CHANGELOG.md").read_text(), changelog)
                self.assertEqual(
                    (root / "Info.plist").read_text(), PLIST.format(version="0.1")
                )

    def test_the_page_of_a_release_says_how_to_install_and_lists_that_version_only(
        self,
    ) -> None:
        """Print the release page with the install instructions and that version's changes."""
        root = self.folder(FIRST)
        self.run_script(root, "cut", "1.0")
        result = self.run_script(root, "notes", "1.0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout,
            """Download **GPeeks.dmg** from “Assets” at the end of this page, open it and drag GPeeks into \
your Applications folder. GPeeks runs on macOS 14 or later, on Apple silicon and Intel.

GPeeks uses Apple Maps by default. See [Privacy Policy](https://gpeeks.app/go/privacy) for details.

<!-- gpeeks-update {"minimumMacOS":"14.0","reader":2,"writer":3} -->

## Changelog

The first release.

### All changes in detail

- Added the route on a map, with kilometre or mile markers.
- Added German.
""",
        )

    def test_the_page_lists_changes_without_blank_lines_between_them(self) -> None:
        """List the changes of a release one after another, without blank lines between them."""
        spaced = FIRST.replace(
            "mile markers.\n- ", "mile markers.\n\n- [2026-12-20] Added stages.\n\n- "
        )
        root = self.folder(spaced)
        self.run_script(root, "cut", "1.0")
        text = self.run_script(root, "notes", "1.0").stdout
        self.assertEqual(
            text.split("### All changes in detail\n\n")[1],
            "- Added the route on a map, with kilometre or mile markers.\n- Added stages.\n- Added German.\n",
        )

    def test_the_page_groups_changes_by_kind_and_keeps_their_order_within_it(
        self,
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
        root = self.folder(
            SECOND.replace(
                "- [2026-12-22] Fixed opening a track without heights.", entries
            )
        )
        self.run_script(root, "cut", "1.1")
        text = self.run_script(root, "notes", "1.1").stdout
        self.assertEqual(
            text.split("### All changes in detail\n\n")[1],
            """- Added stages.
- Added German.
- Improved the profile.
- Changed the default map.
- Removed the old export.
- Fixed reversed loops.
- Fixed the search.
- The route on a map.
""",
        )
        # The changelog keeps the order of the dates.
        self.assertIn(entries, (root / "CHANGELOG.md").read_text())

    def test_the_page_of_a_later_release_leaves_out_the_one_before(self) -> None:
        """Leave the changes of earlier releases out of the page of a later release."""
        root = self.folder(SECOND, version="1.0")
        self.run_script(root, "cut", "1.0.1")
        text = self.run_script(root, "notes", "1.0.1").stdout
        self.assertEqual(
            text.split("## Changelog\n\n")[1],
            "Tracks open in every case.\n\n### All changes in detail\n\n- Fixed opening a track without heights.\n",
        )

    def test_a_release_from_before_the_entries_had_dates_has_its_page(self) -> None:
        """Print the page of a release whose changelog entries have no dates."""
        result = self.run_script(self.folder(SECOND, version="1.0"), "notes", "1.0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout.split("## Changelog\n\n")[1],
            "The first release.\n\n### All changes in detail\n\n- The route on a map.\n",
        )

    def test_the_page_of_a_preview_lists_what_is_unreleased_and_nothing_released(
        self,
    ) -> None:
        """List the unreleased changes by kind and without dates, and none of an earlier release."""
        entries = "- [2026-12-23] Fixed the search.\n- [2026-12-22] Added stages."
        root = self.folder(
            SECOND.replace(
                "- [2026-12-22] Fixed opening a track without heights.", entries
            ),
            version="1.0",
        )
        result = self.run_script(root, "preview")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout.split("## Changes since GPeeks 1.0\n\n")[1],
            "Tracks open in every case.\n\n- Added stages.\n- Fixed the search.\n",
        )
        # Above the changes stands what the page of a release opens with, and nothing more.
        released = self.run_script(root, "notes", "1.0").stdout
        self.assertEqual(
            result.stdout.split("## Changes")[0],
            released.split("<!-- gpeeks-update")[0],
        )
        # The website reads this comment from releases; a preview is none.
        self.assertNotIn("gpeeks-update", result.stdout)

    def test_the_page_of_a_preview_links_to_the_privacy_policy(self) -> None:
        """Link to the privacy policy above the changes, as the page of a release does."""
        root = self.folder(SECOND, version="1.0")
        result = self.run_script(root, "preview")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(
            "(https://gpeeks.app/go/privacy)", result.stdout.split("## Changes")[0]
        )

    def test_a_preview_with_nothing_unreleased_still_has_its_page(self) -> None:
        """Print the page of a preview where the changelog has no unreleased entry."""
        root = self.folder(FIRST)
        self.run_script(root, "cut", "1.0")
        result = self.run_script(root, "preview")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("\n- ", result.stdout)

    def test_a_tag_without_its_changelog_or_its_version_makes_no_page(self) -> None:
        """Print no page and fail for a tag whose changelog section or version is missing."""
        cut = self.folder(FIRST)
        self.run_script(cut, "cut", "1.0")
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
            with self.subTest(message=message):
                result = self.run_script(
                    self.folder(changelog, version=plist), "notes", version
                )
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
                self.assertIn(message, result.stderr)


if __name__ == "__main__":
    unittest.main()
