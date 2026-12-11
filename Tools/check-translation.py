#!/usr/bin/env python3
"""Checks the translation of one language against the German one, which has every text.

Tools/check-translation.py fr   lists the texts German has and fr has not, the lines fr has that
                                German has not, and every line whose placeholders (%@, %d) differ
                                from those of its English key. Exits 1 when it found any.
Tools/check-translation.py de   only the placeholders: German is complete by definition, and English is
                                the source, with a file only for the few keys that are not English.

The .strings files are read by plutil, as the system reads them: a file plutil cannot read is
reported as such, and is what breaks every text of that language in the app.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

RESOURCES = Path(__file__).resolve().parent.parent / "Resources"
FILES = ["Localizable.strings", "InfoPlist.strings"]
PLACEHOLDER = re.compile(r"%(?:\d+\$)?([@d])")
# Keys that are not English texts: their value has no placeholders to compare with.
NOT_TEXT = re.compile(r"^[A-Za-z]+(\.[A-Za-z]+)+$|^NS[A-Za-z]+$")


def read(path):
    if not path.exists():
        return None
    result = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(path)], capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"{path}: plutil cannot read it: {result.stderr.strip() or result.stdout.strip()}")
    return json.loads(result.stdout)


def placeholders(text):
    return sorted(PLACEHOLDER.findall(text))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    language = sys.argv[1]
    problems = 0
    for name in FILES:
        german = read(RESOURCES / "de.lproj" / name) or {}
        path = RESOURCES / f"{language}.lproj" / name
        other = read(path)
        if other is None and language == "en":
            continue
        if other is None:
            print(f"{path.relative_to(RESOURCES.parent)}: missing")
            problems += 1
            continue
        if language not in ("de", "en"):
            for key in sorted(german.keys() - other.keys()):
                print(f"{name}: not translated: {key!r}")
                problems += 1
            for key in sorted(other.keys() - german.keys()):
                print(f"{name}: not in German, so no longer in the app or mistyped: {key!r}")
                problems += 1
        for key, value in other.items():
            if NOT_TEXT.match(key):
                continue
            if placeholders(key) != placeholders(value):
                print(f"{name}: placeholders differ: {key!r} = {value!r}")
                problems += 1
    if problems:
        sys.exit(1)
    print(f"{language}: complete, placeholders as in English")


main()
