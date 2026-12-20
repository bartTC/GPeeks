#!/usr/bin/env python3
"""The texts of GPeeks as the source has them, and the translations measured against them.

Tools/check-translation.py check fr   lists the texts of the source that fr does not translate, the
                                      lines of fr that no text of the source has any more (or that
                                      are mistyped), and every line whose placeholders (%@, %d)
                                      differ from those of its English text. Exits 1 when it found any.
Tools/check-translation.py new fr     writes Resources/fr.lproj with every text of the source, each
                                      with its English text as the translation, to be translated.

English is the source. Its texts are what the compiler finds in it: it builds GPeeks once more,
apart in .build/translations, and lists every literal that is a LocalizedStringKey (the texts of
SwiftUI) or a String.LocalizationValue (what goes through L("…")). Besides those:

- Resources/en.lproj/Localizable.strings, the few keys that are not English texts (gain.unit),
  with their English text;
- Info.plist, what the system shows of the app: the names of the document types, and the
  questions before GPeeks may use a service of another app (…UsageDescription).

The .strings files are read by plutil, as the system reads them: a file plutil cannot read is
reported as such, and is what breaks every text of that language in the app.
"""
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
SOURCES = ROOT / "Sources" / "GPeeks"
BUILD = ROOT / ".build" / "translations"
PLACEHOLDER = re.compile(r"%(?:\d+\$)?(@|d|lld)")


def read(path):
    if not path.exists():
        return None
    result = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(path)], capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"{path}: plutil cannot read it: {result.stderr.strip() or result.stdout.strip()}")
    return json.loads(result.stdout)


def source_texts():
    """The texts of the Swift source, in the order of their files and lines: {key: (english, where)}."""
    strings = BUILD / "strings"
    strings.mkdir(parents=True, exist_ok=True)
    build = subprocess.run(
        ["swift", "build", "--scratch-path", str(BUILD),
         "-Xswiftc", "-emit-localized-strings", "-Xswiftc", "-emit-localized-strings-path", "-Xswiftc", str(strings)],
        cwd=ROOT, capture_output=True, text=True)
    if build.returncode != 0:
        sys.exit(f"The build that lists the texts failed:\n{build.stdout}{build.stderr}")
    texts = {}
    # An incremental build leaves the lists of unchanged files as they were; that of a file that is
    # gone stays behind too, and is left out here.
    for path in sorted(strings.glob("*.stringsdata")):
        data = json.loads(path.read_text())
        source = Path(data.get("source", ""))
        if source.parent != SOURCES or not source.exists():
            continue
        entries = data.get("tables", {}).get("Localizable", [])
        for entry in sorted(entries, key=lambda e: e["location"]["startingLine"]):
            texts.setdefault(entry["key"], (entry["key"], f"{source.name}:{entry['location']['startingLine']}"))
    for key, english in (read(RESOURCES / "en.lproj" / "Localizable.strings") or {}).items():
        texts[key] = (english, "en.lproj/Localizable.strings")
    return texts


def info_plist_texts():
    """What the system shows of the app, from Info.plist: {key: (english, where)}."""
    info = plistlib.loads((ROOT / "Info.plist").read_bytes())
    texts = {}
    for kind in info.get("CFBundleDocumentTypes", []):
        if name := kind.get("CFBundleTypeName"):
            texts[name] = (name, "Info.plist")
    for key, value in info.items():
        if key.endswith("UsageDescription"):
            texts[key] = (value, "Info.plist")
    return texts


def placeholders(text):
    return sorted("d" if kind == "lld" else kind for kind in PLACEHOLDER.findall(text))


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def check(language):
    if language == "en":
        sys.exit("English is the source: it has no translation to check.")
    problems = 0
    for name, texts in [("Localizable.strings", source_texts()), ("InfoPlist.strings", info_plist_texts())]:
        path = RESOURCES / f"{language}.lproj" / name
        translation = read(path)
        if translation is None:
            print(f"{path.relative_to(ROOT)}: missing")
            problems += 1
            continue
        for key in texts.keys() - translation.keys():
            print(f"{name}: not translated: {key!r} ({texts[key][1]})")
            problems += 1
        for key in sorted(translation.keys() - texts.keys()):
            print(f"{name}: not in the source, so no longer in the app or mistyped: {key!r}")
            problems += 1
        for key, value in translation.items():
            if key in texts and placeholders(texts[key][0]) != placeholders(value):
                print(f"{name}: placeholders differ from the English text: {key!r} = {value!r}")
                problems += 1
    if problems:
        sys.exit(1)
    print(f"{language}: every text of the source, placeholders as in English")


def new(language):
    folder = RESOURCES / f"{language}.lproj"
    if folder.exists():
        sys.exit(f"{folder.relative_to(ROOT)} exists already.")
    folder.mkdir()
    for name, texts in [("Localizable.strings", source_texts()), ("InfoPlist.strings", info_plist_texts())]:
        lines, last = [], None
        for key, (english, where) in texts.items():
            group = where.split(":")[0]
            if group != last:
                lines.append(("" if last is None else "\n") + f"/* {group} */")
                last = group
            lines.append(f"{quoted(key)} = {quoted(english)};")
        (folder / name).write_text("\n".join(lines) + "\n")
        print(f"{(folder / name).relative_to(ROOT)}: {len(texts)} texts, in English")


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("check", "new"):
        sys.exit(__doc__)
    (check if sys.argv[1] == "check" else new)(sys.argv[2])


main()
