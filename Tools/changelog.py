#!/usr/bin/env python3
"""CHANGELOG.md at a release.

changelog.py cut 0.2.0     what is under [Unreleased] becomes the section [0.2.0] of today, below a new,
                           empty [Unreleased]; the links at the end compare each with the one before.
changelog.py notes 0.2.0   prints the text of the section [0.2.0], for the page of the release.

A third argument names another file than CHANGELOG.md, for trying it on a copy.
"""

import datetime
import pathlib
import re
import sys

REPOSITORY = "https://github.com/bartTC/GPeeks"
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
# A section runs to the next heading of its level, the links at the end, or the end of the file.
END = r"(?=^## |^\[[^\]]+\]: |\Z)"


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    sys.exit(1)


def section(text: str, name: str) -> re.Match | None:
    return re.search(rf"^## \[{re.escape(name)}\][^\n]*\n(.*?){END}", text, re.M | re.S | re.I)


def notes(text: str, version: str) -> str:
    found = section(text, version)
    if not found or not found.group(1).strip():
        fail(f"CHANGELOG.md has no section [{version}], or it is empty")
    return found.group(1).strip() + "\n"


def cut(text: str, version: str, today: str) -> str:
    if section(text, version):
        fail(f"CHANGELOG.md has a section [{version}] already")
    unreleased = section(text, "Unreleased")
    if not unreleased or not unreleased.group(1).strip():
        fail("CHANGELOG.md has nothing under [Unreleased] to release")
    before = re.search(r"^## \[(\d+\.\d+\.\d+)\]", text[unreleased.end() :], re.M)
    head = f"## [Unreleased]\n\n## [{version}] - {today}\n\n{unreleased.group(1).strip()}\n\n"
    text = text[: unreleased.start()] + head + text[unreleased.end() :]

    link = (
        f"{REPOSITORY}/compare/v{before.group(1)}...v{version}"
        if before
        else f"{REPOSITORY}/releases/tag/v{version}"
    )
    # The links at the end, sorted by their label, as mdformat sorts them.
    definition = re.compile(r"^\[([^\]]+)\]: \S+\n?", re.M)
    links = {label.lower(): line.strip() for line, label in ((m.group(0), m.group(1)) for m in definition.finditer(text))}
    links["unreleased"] = f"[unreleased]: {REPOSITORY}/compare/v{version}...HEAD"
    links[version] = f"[{version}]: {link}"
    text = definition.sub("", text).rstrip("\n")
    return text + "\n\n" + "\n".join(links[label] for label in sorted(links)) + "\n"


def main() -> None:
    if len(sys.argv) not in (3, 4) or sys.argv[1] not in ("cut", "notes"):
        fail(__doc__.strip())
    command, version = sys.argv[1], sys.argv[2]
    if not VERSION.match(version):
        fail(f"a version is three numbers, as 0.2.0, not {version}")
    path = pathlib.Path(sys.argv[3]) if len(sys.argv) == 4 else pathlib.Path(__file__).resolve().parent.parent / "CHANGELOG.md"
    text = path.read_text()
    if command == "notes":
        sys.stdout.write(notes(text, version))
    else:
        path.write_text(cut(text, version, datetime.date.today().isoformat()))


if __name__ == "__main__":
    main()
