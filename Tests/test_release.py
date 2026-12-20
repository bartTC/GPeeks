"""Run python3 Tests/test_release.py: what Tools/release.py makes of a changelog and Info.plist."""

import datetime
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TODAY = datetime.date.today().isoformat()

PLIST = """<plist version="1.0">
<dict>
    <key>CFBundleShortVersionString</key><string>{version}</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
"""

# Nothing released yet: two entries, the first wrapped over two lines.
FIRST = """# Changelog

All notable changes are listed here.

## [Unreleased]

### Added

- The route on a map, with kilometre or
  mile markers.
- English and German.

[unreleased]: https://github.com/bartTC/GPeeks/commits/main
"""

# 1.0 is out, and one fix waits under Unreleased.
SECOND = """# Changelog

## [Unreleased]

### Fixed

- A track without heights opens.

## [1.0] - 2026-12-21

### Added

- The route on a map.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD
"""


class ReleaseTests(unittest.TestCase):
    def folder(self, changelog, version="0.1"):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        (root / "CHANGELOG.md").write_text(changelog)
        (root / "Info.plist").write_text(PLIST.format(version=version))
        return root

    def run_script(self, root, *arguments):
        return subprocess.run(
            [sys.executable, "-I", ROOT / "Tools/release.py", *arguments],
            env={**os.environ, "ROOT": str(root)},
            capture_output=True,
            text=True,
        )

    def test_the_first_release_takes_what_was_unreleased(self):
        root = self.folder(FIRST)
        self.assertEqual(self.run_script(root, "cut", "1.0").returncode, 0)
        self.assertEqual(
            (root / "CHANGELOG.md").read_text(),
            f"""# Changelog

All notable changes are listed here.

## [Unreleased]

## [1.0] - {TODAY}

### Added

- The route on a map, with kilometre or
  mile markers.
- English and German.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD
""",
        )

    def test_a_release_writes_its_version_into_info_plist_and_nothing_else(self):
        root = self.folder(FIRST)
        self.run_script(root, "cut", "1.0")
        self.assertEqual((root / "Info.plist").read_text(), PLIST.format(version="1.0"))
        self.assertEqual(self.run_script(root, "version").stdout, "1.0\n")

    def test_a_later_release_is_compared_with_the_one_before(self):
        root = self.folder(SECOND, version="1.0")
        self.assertEqual(self.run_script(root, "cut", "1.0.1").returncode, 0)
        self.assertEqual(
            (root / "CHANGELOG.md").read_text(),
            f"""# Changelog

## [Unreleased]

## [1.0.1] - {TODAY}

### Fixed

- A track without heights opens.

## [1.0] - 2026-12-21

### Added

- The route on a map.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[1.0.1]: https://github.com/bartTC/GPeeks/compare/v1.0...v1.0.1
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0.1...HEAD
""",
        )

    def test_nothing_is_released_twice_or_empty_or_without_a_version(self):
        cases = [
            (SECOND, "1.0", "has a section [1.0] already"),
            (SECOND.replace("- A track without heights opens.\n", ""), "1.1", "nothing under [Unreleased]"),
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
                self.assertEqual((root / "Info.plist").read_text(), PLIST.format(version="0.1"))

    def test_the_page_of_a_release_says_how_to_install_and_lists_that_version_only(self):
        root = self.folder(FIRST)
        self.run_script(root, "cut", "1.0")
        result = self.run_script(root, "notes", "1.0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout,
            """Download **GPeeks.dmg** from “Assets” at the end of this page, open it and drag GPeeks into \
your Applications folder. GPeeks runs on macOS 14 or later, on Apple silicon and Intel.

## Changelog

### Added

- The route on a map, with kilometre or mile markers.
- English and German.
""",
        )

    def test_the_page_of_a_later_release_leaves_out_the_one_before(self):
        root = self.folder(SECOND, version="1.0")
        self.run_script(root, "cut", "1.0.1")
        text = self.run_script(root, "notes", "1.0.1").stdout
        self.assertIn("- A track without heights opens.", text)
        self.assertNotIn("The route on a map", text)
        self.assertNotIn("[1.0]", text)

    def test_a_tag_without_its_changelog_or_its_version_makes_no_page(self):
        cut = self.folder(FIRST)
        self.run_script(cut, "cut", "1.0")
        released = (cut / "CHANGELOG.md").read_text()
        cases = [
            # The changelog was not brought up to date before the tag.
            (FIRST, "1.0", "1.0", "no section [1.0]"),
            # The section is there, Info.plist still has the version before.
            (released, "0.1", "1.0", "Info.plist has the version 0.1, not 1.0"),
            # A heading with nothing below it.
            (released.replace("- English and German.\n", "").replace("- The route on a map, with kilometre or\n  mile markers.\n", ""), "1.0", "1.0", "has no entry"),
            # What is unreleased is never the text of a release.
            (FIRST, "0.1", "Unreleased", "two or three numbers"),
        ]
        for changelog, plist, version, message in cases:
            with self.subTest(message=message):
                result = self.run_script(self.folder(changelog, version=plist), "notes", version)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
                self.assertIn(message, result.stderr)


if __name__ == "__main__":
    unittest.main()
