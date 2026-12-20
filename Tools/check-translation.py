#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["rich"]
# ///
"""The texts of GPeeks as the source has them, and the translations measured against them.

Tools/check-translation.py check [fr] [--asc|--desc]
                                      shows every text of the source with its translation in fr, and
                                      marks with ✗ the texts fr does not translate, the lines of fr
                                      that no text of the source has any more (or that are mistyped),
                                      and every line whose placeholders (%@, %d) differ from those
                                      of its English text; without a language, does so for
                                      every translation. Last it says of each whether it is complete,
                                      and exits 1 when one is not. The texts are in the order of
                                      the source, where what belongs together stands together;
                                      --asc or --desc sorts them by their English text instead.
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
# The name of a language as the system reads its folder: language, then script and region if any.
LANGUAGE = re.compile(r"[a-z]{2,3}(-[A-Z][a-z]{3})?(-([A-Z]{2}|[0-9]{3}))?")
PLACEHOLDER = re.compile(r"%(?:\d+\$)?(@|d|lld)")


def read(path):
    if not path.exists():
        return None
    result = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(path)], capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"{path}: plutil cannot read it: {result.stderr.strip() or result.stdout.strip()}")
    return json.loads(result.stdout)


def source_texts():
    """The texts of the Swift source, in the order of their files and lines: {key: (english, where, comment)}."""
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
            where = f"{source.name}:{entry['location']['startingLine']}"
            texts.setdefault(entry["key"], (entry["key"], where, entry.get("comment", "")))
    english_file = RESOURCES / "en.lproj" / "Localizable.strings"
    notes = comments(english_file)
    for key, english in (read(english_file) or {}).items():
        texts[key] = (english, "en.lproj/Localizable.strings", notes.get(key, ""))
    return texts


def comments(path):
    """The comment right above each line of a strings file, which plutil leaves out: {key: comment}."""
    if not path.exists():
        return {}
    found = re.finditer(r'/\*\s*((?:(?!\*/).)*?)\s*\*/\s*\n\s*"((?:[^"\\]|\\.)*)"\s*=', path.read_text(), re.S)
    return {match.group(2): match.group(1) for match in found}


def info_plist_texts():
    """What the system shows of the app, from Info.plist: {key: (english, where, comment)}."""
    info = plistlib.loads((ROOT / "Info.plist").read_bytes())
    texts = {}
    for kind in info.get("CFBundleDocumentTypes", []):
        if name := kind.get("CFBundleTypeName"):
            texts[name] = (name, "Info.plist", "")
    for key, value in info.items():
        if key.endswith("UsageDescription"):
            texts[key] = (value, "Info.plist", "")
    return texts


def placeholders(text):
    return sorted("d" if kind == "lld" else kind for kind in PLACEHOLDER.findall(text))


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def languages():
    """Every translation in Resources: each folder of a language but English, the source."""
    return sorted(path.stem for path in RESOURCES.glob("*.lproj") if path.stem != "en")


def proper(name):
    """The name written as the system wants it: de_at → de-AT, zh-hans → zh-Hans."""
    parts = re.split(r"[-_]", name)
    def part(text, first):
        if first:
            return text.lower()
        return text.title() if len(text) == 4 else text.upper()
    return "-".join(part(text, index == 0) for index, text in enumerate(parts) if text)


def misnamed(name):
    """What is wrong with the name of a language, or None: the system does not read a folder whose
    name it does not know, and shows another language without a word."""
    if LANGUAGE.fullmatch(name):
        return None
    suggestion = proper(name)
    hint = f", use {suggestion}" if LANGUAGE.fullmatch(suggestion) else ""
    return f"not a name the system reads (language-Script-REGION, as de-AT or zh-Hans){hint}"


def check(names, order=None):
    """Shows every text with its translations side by side, one column for each language, marks what
    is wrong, and says last of each language whether it is complete."""
    if "en" in names:
        sys.exit("English is the source: it has no translation to check.")
    console = Console()
    wrong_names = {name: misnamed(name) for name in names if misnamed(name)}
    names = [name for name in names if name not in wrong_names]
    sources = [("Localizable.strings", source_texts()), ("InfoPlist.strings", info_plist_texts())]
    counts = {language: {"not translated": 0, "left over": 0, "with other placeholders": 0} for language in names}
    for name, texts in sources:
        translations = {}
        for language in names:
            path = RESOURCES / f"{language}.lproj" / name
            translations[language] = read(path)
            if translations[language] is None:
                console.print(Text(f"✗ {path.relative_to(ROOT)}: missing", style="bold red"))
                translations[language] = {}
        table = Table(title=name, title_justify="left", box=RULES, header_style="bold", expand=True)
        table.add_column("", width=1, no_wrap=True)
        table.add_column("English", ratio=1, overflow="fold")
        for language in names:
            table.add_column(language, ratio=1, overflow="fold")
        rows = list(texts.items())
        if order:
            rows.sort(key=lambda row: row[1][0].casefold(), reverse=order == "--desc")
        for key, (english, where, comment) in rows:
            cells, wrong = [], False
            for language in names:
                translation = translations[language]
                if key not in translation:
                    cells.append(Text(f"not translated · {where}", style="red"))
                    counts[language]["not translated"] += 1
                    wrong = True
                elif placeholders(english) != placeholders(translation[key]):
                    cells.append(Text(translation[key]) + Text("  placeholders differ", style="red"))
                    counts[language]["with other placeholders"] += 1
                    wrong = True
                else:
                    cells.append(Text(translation[key]))
            source = Text(english) + (Text(f" ({comment})", style="grey50") if comment else Text())
            table.add_row(Text("✗", style="red") if wrong else Text("-", style="grey50"), source, *cells)
        left_over = sorted({key for translation in translations.values() for key in translation} - texts.keys())
        for key in left_over:
            cells = []
            for language in names:
                if key in translations[language]:
                    cells.append(Text(translations[language][key]) + Text("  left over", style="red"))
                    counts[language]["left over"] += 1
                else:
                    cells.append("")
            table.add_row(Text("✗", style="red"), Text(key, style="strike"), *cells)
        console.print(table)
        console.print()
    total = sum(len(texts) for _, texts in sources)
    summary = Table(box=RULES, show_header=False, expand=True)
    summary.add_column()
    for name, problem in wrong_names.items():
        summary.add_row(Text(f"✗ {name}: {problem}", style="bold red"))
    for language, found in counts.items():
        problems = [f"{count} {what}" for what, count in found.items() if count]
        if problems:
            summary.add_row(Text(f"✗ {language}: not complete: {', '.join(problems)}", style="bold red"))
        else:
            summary.add_row(Text(f"✓ {language}: all {total} texts translated", style="bold green"))
    console.print(summary)
    if wrong_names or any(sum(found.values()) for found in counts.values()):
        sys.exit(1)


def new(language):
    if problem := misnamed(language):
        sys.exit(f"{language}: {problem}.")
    folder = RESOURCES / f"{language}.lproj"
    if folder.exists():
        sys.exit(f"{folder.relative_to(ROOT)} exists already.")
    folder.mkdir()
    for name, texts in [("Localizable.strings", source_texts()), ("InfoPlist.strings", info_plist_texts())]:
        lines, last = [], None
        for key, (english, where, _) in texts.items():
            group = where.split(":")[0]
            if group != last:
                lines.append(("" if last is None else "\n") + f"/* {group} */")
                last = group
            lines.append(f"{quoted(key)} = {quoted(english)};")
        (folder / name).write_text("\n".join(lines) + "\n")
        print(f"{(folder / name).relative_to(ROOT)}: {len(texts)} texts, in English")


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "check":
        orders = [arg for arg in sys.argv[2:] if arg in ("--asc", "--desc")]
        names = [arg for arg in sys.argv[2:] if arg not in orders]
        if len(orders) > 1 or any(name.startswith("-") for name in names):
            sys.exit(__doc__)
        check(names or languages(), orders[0] if orders else None)
    elif len(sys.argv) == 3 and sys.argv[1] == "new":
        new(sys.argv[2])
    else:
        sys.exit(__doc__)


main()
