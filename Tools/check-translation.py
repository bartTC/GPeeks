#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["rich"]
# ///
"""The texts of GPeeks as the source has them, and the translations measured against them.

Tools/check-translation.py check [fr] shows every text of the source with its translation in fr, and
                                      marks with ✗ the texts fr does not translate, the lines of fr
                                      that no text of the source has any more (or that are mistyped),
                                      and every line whose placeholders (%@, %d) differ from those
                                      of its English text; without a language, does so for
                                      every translation. Last it says of each whether it is complete,
                                      and exits 1 when one is not.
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

from rich.box import Box
from rich.console import Console
from rich.table import Table
from rich.text import Text

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
SOURCES = ROOT / "Sources" / "GPeeks"
BUILD = ROOT / ".build" / "translations"
# A rule above and below the table, and nothing in it or at its sides.
RULES = Box("────\n    \n    \n    \n    \n    \n    \n────\n")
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


def languages():
    """Every translation in Resources: each folder of a language but English, the source."""
    return sorted(path.stem for path in RESOURCES.glob("*.lproj") if path.stem != "en")


def check(names):
    """Shows every text with its translation in a table, marks what is wrong, and says last of each
    language whether it is complete."""
    if "en" in names:
        sys.exit("English is the source: it has no translation to check.")
    console = Console()
    sources = [("Localizable.strings", source_texts()), ("InfoPlist.strings", info_plist_texts())]
    results = {}
    for language in names:
        missing, surplus, differ = 0, 0, 0
        for name, texts in sources:
            path = RESOURCES / f"{language}.lproj" / name
            translation = read(path)
            if translation is None:
                console.print(f"[bold red]✗ {path.relative_to(ROOT)}: missing[/]")
                missing += len(texts)
                continue
            table = Table(title=f"{language} · {name}", title_justify="left", box=RULES, header_style="bold", expand=True)
            table.add_column("", width=1, no_wrap=True)
            table.add_column("English", ratio=1, overflow="fold")
            table.add_column(language, ratio=1, overflow="fold")
            for key, (english, where) in texts.items():
                if key not in translation:
                    table.add_row("[red]✗[/]", Text(english), Text(f"not translated · {where}", style="red"))
                    missing += 1
                elif placeholders(english) != placeholders(translation[key]):
                    table.add_row("[red]✗[/]", Text(english), Text(translation[key]) + Text("  placeholders differ", style="red"))
                    differ += 1
                else:
                    table.add_row("", Text(english), Text(translation[key]))
            for key in sorted(translation.keys() - texts.keys()):
                table.add_row("[red]✗[/]", Text(key), Text(translation[key]) + Text("  left over", style="red"))
                surplus += 1
            console.print(table)
            console.print()
        results[language] = (missing, surplus, differ)
    total = sum(len(texts) for _, texts in sources)
    summary = Table(box=RULES, show_header=False, expand=True)
    summary.add_column()
    for language, (missing, surplus, differ) in results.items():
        if missing or surplus or differ:
            problems = [f"{count} {what}" for count, what in
                        [(missing, "not translated"), (surplus, "left over"), (differ, "with other placeholders")] if count]
            summary.add_row(f"[bold red]✗ {language}: not complete: {', '.join(problems)}[/]")
        else:
            summary.add_row(f"[bold green]✓ {language}: all {total} texts translated, placeholders as in English[/]")
    console.print(summary)
    if any(sum(counts) for counts in results.values()):
        sys.exit(1)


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
    if len(sys.argv) >= 2 and sys.argv[1] == "check":
        check(sys.argv[2:] or languages())
    elif len(sys.argv) == 3 and sys.argv[1] == "new":
        new(sys.argv[2])
    else:
        sys.exit(__doc__)


main()
