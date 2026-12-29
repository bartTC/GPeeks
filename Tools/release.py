#!/usr/bin/env python3
"""
CHANGELOG.md and Info.plist at a release.

release.py cut 1.0     what is under [Unreleased] of the Mac app, a summary and the list of changes, becomes
                       the section [1.0] of today, below a new, empty [Unreleased]; the links at the end
                       compare each with the one before; Info.plist gets the version 1.0. Companion and
                       the skill have no releases: their lists stay as they are.
release.py notes 1.0   prints the text of the page of the release: how to install GPeeks, map privacy, then the
                       section [1.0] under "Changelog", its changes grouped by kind and without their dates.
                       Refuses where the section is missing or has no entry, or Info.plist has another
                       version: a release whose three places disagree is not made.
release.py preview 2026-12-29
                       prints the text of the page of a preview built on that day: that it is no
                       release, how to install it, and what is under [Unreleased].
release.py version     prints the version in Info.plist.

The files are those of the repository; ROOT in the environment names another folder, for trying it on
copies. Tests/test_release.py holds what is expected.
"""

import datetime as dt
import json
import os
import pathlib
import plistlib
import re
import sys
from typing import NoReturn

REPOSITORY = "https://github.com/bartTC/GPeeks"
NUMBERS = r"\d+\.\d+(?:\.\d+)?"
VERSION = re.compile(rf"^{NUMBERS}$")
DAY = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# A section runs to the next heading of its level or above, the links at the end, or the end of the file.
END = r"(?=^#{2,3} |^\[[^\]]+\]: |\Z)"
# The lines of Info.plist, read and written by hand: plutil would write the whole file anew.
PLIST_VERSION = re.compile(
    r"(<key>CFBundleShortVersionString</key><string>)([^<]*)(</string>)"
)
PLIST_MINIMUM = re.compile(
    r"<key>LSMinimumSystemVersion</key><string>(\d+(?:\.\d+)*)</string>"
)
# What starts a line of its own in Markdown: a heading, an entry of a list, a row of a table.
BLOCK = re.compile(r"(#+ |[-*+] |\d+\. |\|)")
# The order of the changes on the page of a release: what is new first, repairs last.
KINDS = ("Added", "Improved", "Changed", "Removed", "Fixed")
# The highest GPX support level that the Mac app's update check accepts.
HIGHEST_SUPPORT_LEVEL = 999_999_999

ROOT = pathlib.Path(
    os.environ.get("ROOT") or pathlib.Path(__file__).resolve().parent.parent
)
CHANGELOG = ROOT / "CHANGELOG.md"
PLIST = ROOT / "Info.plist"


# A notice of the pages on GitHub. On the page of a release it stays above "Changelog", since the
# website imports what is below that heading.
PRIVACY = (
    "GPeeks uses Apple Maps by default. "
    "See [Privacy Policy](https://gpeeks.app/go/privacy) for details."
)


def fail(message: str) -> NoReturn:
    """Print the message to stderr and exit with status 1."""
    print(message, file=sys.stderr)
    sys.exit(1)


def section(text: str, name: str) -> re.Match[str] | None:
    """Find the section [name] of a changelog, from its heading to the next section."""
    return re.search(
        rf"^### \[{re.escape(name)}\][^\n]*\n(.*?){END}",
        text,
        re.MULTILINE | re.DOTALL | re.IGNORECASE,
    )


def plist_version(text: str) -> str:
    """Return the version that Info.plist names, failing where it has no such line."""
    found = PLIST_VERSION.search(text)
    if not found:
        fail("Info.plist has no CFBundleShortVersionString on one line")
    return found.group(2)


def unwrap(text: str) -> str:
    """
    Each paragraph and each entry of a list on one line.

    The changelog is wrapped at 80 characters. GitHub shows the text of a release as it shows a
    comment, where the end of a line is a line break: an entry would break where the file wraps.
    """
    lines: list[str] = []
    fenced = False
    for line in text.splitlines():
        words = line.strip()
        if words.startswith("```"):
            fenced = not fenced
            lines.append(line.rstrip())
        elif (
            fenced
            or not words
            or not lines
            or not lines[-1]
            or BLOCK.match(words)
            or lines[-1].lstrip().startswith(("#", "```"))
        ):
            lines.append(line.rstrip())
        else:
            lines[-1] += " " + words
    return "\n".join(lines)


def by_kind(changes: str) -> str:
    """
    Return the entries of a list grouped by their first word, in the order of KINDS, without blank lines.

    Entries of one kind keep their order. Those that start with another word, as in 1.0, come last.
    """

    def rank(entry: str) -> int:
        word = entry.split()[1]
        return KINDS.index(word) if word in KINDS else len(KINDS)

    entries = [
        entry.strip()
        for entry in re.split(r"^(?=- )", changes, flags=re.MULTILINE)
        if entry.strip()
    ]
    return "\n".join(sorted(entries, key=rank))


def minimum_system(plist: str) -> str:
    """Return the oldest macOS that Info.plist names, failing where it has no such line."""
    minimum = PLIST_MINIMUM.search(plist)
    if not minimum:
        fail("Info.plist has no LSMinimumSystemVersion on one line")
    return minimum.group(1)


def install(minimum: str) -> str:
    """Say which file to download and what to do with it, for somebody who has never been on GitHub."""
    system = re.sub(r"(\.0)+$", "", minimum)
    return (
        "Download **GPeeks.dmg** from “Assets” at the end of this page, open it and drag GPeeks into "
        f"your Applications folder. GPeeks runs on macOS {system} or later, on Apple silicon and Intel."
    )


def changes_of(section_text: str) -> tuple[str, str]:
    """
    Return the summary of a section and its entries, grouped by kind and without their dates.

    When a change was made says nothing to somebody who gets them all with one download. The
    summary ends with an empty line where there is one; a section without entries has none.
    """
    text = unwrap(section_text.strip())
    text = re.sub(r"^- \[\d{4}-\d{2}-\d{2}\] ", "- ", text, flags=re.MULTILINE)
    first = re.search(r"^- ", text, re.MULTILINE)
    if not first:
        return text, ""
    return text[: first.start()], by_kind(text[first.start() :])


def preview(changelog: str, plist: str, day: str) -> str:
    """Return the text of the page of a preview: what it is, how to install it, map privacy, what is unreleased."""
    version = plist_version(plist)
    unreleased = section(changelog, "Unreleased")
    summary, changes = changes_of(unreleased.group(1)) if unreleased else ("", "")
    what = (
        f"A preview of GPeeks, built on {day} from the main branch, after GPeeks {version}. "
        "It is not a release: the website does not list it, and GPeeks does not offer it as an update."
    )
    listed = (
        summary + changes
    ).strip() or "No changes are listed in the changelog yet."
    return (
        f"{what}\n\n{install(minimum_system(plist))}\n\n{PRIVACY}\n\n"
        f"## Changes since GPeeks {version}\n\n{listed}\n"
    )


def notes(changelog: str, plist: str, version: str) -> str:
    """Return the text of the page of a release, failing where the release is not ready."""
    found = section(changelog, version)
    if not found:
        fail(
            f"CHANGELOG.md has no section [{version}]: was the tag set without just release publish?"
        )
    if not re.search(r"^- ", found.group(1), re.MULTILINE):
        fail(f"The section [{version}] of CHANGELOG.md has no entry")
    if plist_version(plist) != version:
        fail(
            f"Info.plist has the version {plist_version(plist)}, not {version}: was the tag set without just release publish?"
        )
    minimum = minimum_system(plist)
    summary, changes = changes_of(found.group(1))
    # The website has the same heading between the two (Website/src/changelog.ts).
    text = summary + "### All changes in detail\n\n" + changes
    # Freeze these values at the tag. A later website build may be on a different version.
    info = plistlib.loads(plist.encode())
    levels = {
        "reader": info.get("GPeeksReaderLevel"),
        "writer": info.get("GPeeksWriterLevel"),
    }
    if not all(
        type(level) is int and 1 <= level <= HIGHEST_SUPPORT_LEVEL
        for level in levels.values()
    ):
        fail("Missing or invalid GPX support levels in Info.plist")
    metadata = json.dumps({"minimumMacOS": minimum, **levels}, separators=(",", ":"))
    return f"{install(minimum)}\n\n{PRIVACY}\n\n<!-- gpeeks-update {metadata} -->\n\n## Changelog\n\n{text}\n"


def cut(text: str, version: str, today: str) -> str:
    """Return the changelog with [Unreleased] released as the section of a version."""
    if section(text, version):
        fail(f"CHANGELOG.md has a section [{version}] already")
    unreleased = section(text, "Unreleased")
    if not unreleased or not re.search(r"^- ", unreleased.group(1), re.MULTILINE):
        fail("CHANGELOG.md has nothing under [Unreleased] to release")
    if unreleased.group(1).lstrip().startswith(("- ", "#")):
        fail(
            "[Unreleased] in CHANGELOG.md has no summary above its list: write it and commit it first"
        )
    before = re.search(rf"^### \[({NUMBERS})\]", text[unreleased.end() :], re.MULTILINE)
    head = f"### [Unreleased]\n\n### [{version}] - {today}\n\n{unreleased.group(1).strip()}\n\n"
    text = text[: unreleased.start()] + head + text[unreleased.end() :]

    link = (
        f"{REPOSITORY}/compare/v{before.group(1)}...v{version}"
        if before
        else f"{REPOSITORY}/releases/tag/v{version}"
    )
    # Keep the link definitions at the end in label order.
    definition = re.compile(r"^\[([^\]]+)\]: \S+\n?", re.MULTILINE)
    links = {m.group(1).lower(): m.group(0).strip() for m in definition.finditer(text)}
    links["unreleased"] = f"[unreleased]: {REPOSITORY}/compare/v{version}...HEAD"
    links[version] = f"[{version}]: {link}"
    text = definition.sub("", text).rstrip("\n")
    return text + "\n\n" + "\n".join(links[label] for label in sorted(links)) + "\n"


def main() -> None:
    """Run the command given on the command line, or fail with the usage text."""
    match sys.argv[1:]:
        case ["version"]:
            print(plist_version(PLIST.read_text()))
        case ["cut" | "notes" as command, version]:
            run(command, version)
        case ["preview", day]:
            if not DAY.match(day):
                fail(f"a day is written as 2026-12-29, not {day}")
            sys.stdout.write(preview(CHANGELOG.read_text(), PLIST.read_text(), day))
        case _:
            fail(__doc__.strip())


def run(command: str, version: str) -> None:
    """Print the notes of a version, or write the release files for it."""
    if not VERSION.match(version):
        fail(f"a version is two or three numbers, as 1.0 or 1.0.1, not {version}")
    changelog, plist = CHANGELOG.read_text(), PLIST.read_text()
    if command == "notes":
        sys.stdout.write(notes(changelog, plist, version))
    else:
        plist_version(plist)
        CHANGELOG.write_text(
            cut(changelog, version, dt.datetime.now().astimezone().date().isoformat())
        )
        PLIST.write_text(
            PLIST_VERSION.sub(
                lambda m: m.group(1) + version + m.group(3), plist, count=1
            )
        )


if __name__ == "__main__":
    main()
