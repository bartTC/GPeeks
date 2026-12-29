#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.15"
# dependencies = ["rich"]
# ///
"""
The texts of GPeeks as the source has them, and the translations measured against them.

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
# Four letters make a script subtag, as in Hans; region subtags are shorter, as in AT.
SCRIPT_LENGTH = 4
PROBLEMS = ("not translated", "left over", "with other placeholders")
type Strings = dict[str, str]
type Entries = dict[str, tuple[str, str, str]]


def read(path: Path) -> Strings | None:
    """
    Return the content of a plist or strings file, or None when it does not exist.

    plutil reads the file as the system does, so a file it cannot read ends the run with its error.
    """
    if not path.exists():
        return None
    result = subprocess.run(
        ["plutil", "-convert", "json", "-o", "-", str(path)],
        capture_output=True,
        check=False,
        text=True,
    )
    if result.returncode != 0:
        sys.exit(
            f"{path}: plutil cannot read it: {result.stderr.strip() or result.stdout.strip()}"
        )
    return json.loads(result.stdout)


def source_texts() -> Entries:
    """Return the texts of the Swift source, in the order of their files and lines: {key: (english, where, comment)}."""
    strings = BUILD / "strings"
    strings.mkdir(parents=True, exist_ok=True)
    build = subprocess.run(
        [
            "swift",
            "build",
            "--scratch-path",
            str(BUILD),
            "-Xswiftc",
            "-emit-localized-strings",
            "-Xswiftc",
            "-emit-localized-strings-path",
            "-Xswiftc",
            str(strings),
        ],
        cwd=ROOT,
        capture_output=True,
        check=False,
        text=True,
    )
    if build.returncode != 0:
        sys.exit(
            f"The build that lists the texts failed:\n{build.stdout}{build.stderr}"
        )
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
            texts.setdefault(
                entry["key"], (entry["key"], where, entry.get("comment", ""))
            )
    english_file = RESOURCES / "en.lproj" / "Localizable.strings"
    notes = comments(english_file)
    for key, english in (read(english_file) or {}).items():
        texts[key] = (english, "en.lproj/Localizable.strings", notes.get(key, ""))
    return texts


def comments(path: Path) -> dict[str, str]:
    """Return the comment right above each line of a strings file, which plutil leaves out: {key: comment}."""
    if not path.exists():
        return {}
    found = re.finditer(
        r'/\*\s*((?:(?!\*/).)*?)\s*\*/\s*\n\s*"((?:[^"\\]|\\.)*)"\s*=',
        path.read_text(),
        re.DOTALL,
    )
    return {match.group(2): match.group(1) for match in found}


def info_plist_texts() -> Entries:
    """Return what the system shows of the app, from Info.plist: {key: (english, where, comment)}."""
    info = plistlib.loads((ROOT / "Info.plist").read_bytes())
    texts = {}
    for kind in info.get("CFBundleDocumentTypes", []):
        if name := kind.get("CFBundleTypeName"):
            texts[name] = (name, "Info.plist", "")
    for key, value in info.items():
        if key.endswith("UsageDescription"):
            texts[key] = (value, "Info.plist", "")
    return texts


def placeholders(text: str) -> list[str]:
    """Return the placeholders of a text, sorted, where %lld counts as %d."""
    return sorted("d" if kind == "lld" else kind for kind in PLACEHOLDER.findall(text))


def quoted(text: str) -> str:
    """Return the text as a quoted .strings string, with quotes, backslashes and newlines escaped."""
    return (
        '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    )


def languages() -> list[str]:
    """Every translation in Resources: each folder of a language but English, the source."""
    return sorted(path.stem for path in RESOURCES.glob("*.lproj") if path.stem != "en")


def proper(name: str) -> str:
    """Return the name written as the system wants it: de_at → de-AT, zh-hans → zh-Hans."""
    parts = re.split(r"[-_]", name)

    def part(text: str, first: bool) -> str:
        if first:
            return text.lower()
        return text.title() if len(text) == SCRIPT_LENGTH else text.upper()

    return "-".join(part(text, index == 0) for index, text in enumerate(parts) if text)


def misnamed(name: str) -> str | None:
    """
    Return what is wrong with the name of a language, or None.

    The system does not read a folder whose name it does not know, and shows another language without a word.
    """
    if LANGUAGE.fullmatch(name):
        return None
    suggestion = proper(name)
    hint = f", use {suggestion}" if LANGUAGE.fullmatch(suggestion) else ""
    return f"not a name the system reads (language-Script-REGION, as de-AT or zh-Hans){hint}"


def check(names: list[str], order: str | None = None) -> None:
    """
    Show every text with its translations side by side.

    One column for each language marks what is wrong, and the summary at the end says whether each language is complete.
    """
    if "en" in names:
        sys.exit("English is the source: it has no translation to check.")
    console = Console()
    wrong_names = {name: problem for name in names if (problem := misnamed(name))}
    names = [name for name in names if name not in wrong_names]
    sources = [
        ("Localizable.strings", source_texts()),
        ("InfoPlist.strings", info_plist_texts()),
    ]
    counts = {language: dict.fromkeys(PROBLEMS, 0) for language in names}
    for name, texts in sources:
        translations = read_translations(name, names, console)
        table, problems = source_table(name, texts, translations, names, order)
        for language, problem in problems:
            counts[language][problem] += 1
        console.print(table)
        console.print()
    total = sum(len(texts) for _, texts in sources)
    print_summary(console, wrong_names, counts, total)
    if wrong_names or any(sum(found.values()) for found in counts.values()):
        sys.exit(1)


def read_translations(
    name: str, names: list[str], console: Console
) -> dict[str, Strings]:
    """Read the file of each language, and print a line for each language that has none."""
    translations: dict[str, Strings] = {}
    for language in names:
        path = RESOURCES / f"{language}.lproj" / name
        translation = read(path)
        if translation is None:
            console.print(
                Text(f"✗ {path.relative_to(ROOT)}: missing", style="bold red")
            )
            translation = {}
        translations[language] = translation
    return translations


def source_table(
    name: str,
    texts: Entries,
    translations: dict[str, Strings],
    names: list[str],
    order: str | None,
) -> tuple[Table, list[tuple[str, str]]]:
    """Return the table of one source file, and its problems as (language, problem) pairs."""
    table = Table(
        title=name,
        title_justify="left",
        box=RULES,
        header_style="bold",
        expand=True,
    )
    table.add_column("", width=1, no_wrap=True)
    table.add_column("English", ratio=1, overflow="fold")
    for language in names:
        table.add_column(language, ratio=1, overflow="fold")
    rows = list(texts.items())
    if order:
        rows.sort(key=lambda row: row[1][0].casefold(), reverse=order == "--desc")
    problems: list[tuple[str, str]] = []
    for key, entry in rows:
        cells, row_problems = text_row(key, entry, translations, names)
        problems.extend(row_problems)
        english, _, comment = entry
        source = Text(english) + (
            Text(f" ({comment})", style="grey50") if comment else Text()
        )
        marker = Text("✗", style="red") if row_problems else Text("-", style="grey50")
        table.add_row(marker, source, *cells)
    left_over = sorted(
        {key for translation in translations.values() for key in translation}
        - texts.keys()
    )
    for key in left_over:
        cells, row_problems = left_over_row(key, translations, names)
        problems.extend(row_problems)
        table.add_row(Text("✗", style="red"), Text(key, style="strike"), *cells)
    return table, problems


def text_row(
    key: str,
    entry: tuple[str, str, str],
    translations: dict[str, Strings],
    names: list[str],
) -> tuple[list[Text], list[tuple[str, str]]]:
    """Return the cell of one text in each language, and the problems among them."""
    english, where, _ = entry
    cells: list[Text] = []
    problems: list[tuple[str, str]] = []
    for language in names:
        cell, problem = translation_cell(key, english, where, translations[language])
        cells.append(cell)
        if problem:
            problems.append((language, problem))
    return cells, problems


def translation_cell(
    key: str, english: str, where: str, translation: Strings
) -> tuple[Text, str | None]:
    """Return the cell of one language for a text, and the problem it has, if any."""
    if key not in translation:
        return Text(f"not translated · {where}", style="red"), "not translated"
    if placeholders(english) != placeholders(translation[key]):
        cell = Text(translation[key]) + Text("  placeholders differ", style="red")
        return cell, "with other placeholders"
    return Text(translation[key]), None


def left_over_row(
    key: str, translations: dict[str, Strings], names: list[str]
) -> tuple[list[Text | str], list[tuple[str, str]]]:
    """Return the cells of a key that no text of the source has, and the languages that still have it."""
    cells: list[Text | str] = []
    problems: list[tuple[str, str]] = []
    for language in names:
        if key in translations[language]:
            cells.append(
                Text(translations[language][key]) + Text("  left over", style="red")
            )
            problems.append((language, "left over"))
        else:
            cells.append("")
    return cells, problems


def print_summary(
    console: Console,
    wrong_names: dict[str, str],
    counts: dict[str, dict[str, int]],
    total: int,
) -> None:
    """Print the verdict on each language, and on each name that is not a language name."""
    summary = Table(box=RULES, show_header=False, expand=True)
    summary.add_column()
    for name, problem in wrong_names.items():
        summary.add_row(Text(f"✗ {name}: {problem}", style="bold red"))
    for language, found in counts.items():
        problems = [f"{count} {what}" for what, count in found.items() if count]
        if problems:
            summary.add_row(
                Text(
                    f"✗ {language}: not complete: {', '.join(problems)}",
                    style="bold red",
                )
            )
        else:
            summary.add_row(
                Text(f"✓ {language}: all {total} texts translated", style="bold green")
            )
    console.print(summary)


def new(language: str) -> None:
    """Create the folder of a language, with every text of the source in English, to be translated."""
    if problem := misnamed(language):
        sys.exit(f"{language}: {problem}.")
    folder = RESOURCES / f"{language}.lproj"
    if folder.exists():
        sys.exit(f"{folder.relative_to(ROOT)} exists already.")
    folder.mkdir()
    for name, texts in [
        ("Localizable.strings", source_texts()),
        ("InfoPlist.strings", info_plist_texts()),
    ]:
        lines, last = [], None
        for key, (english, where, _) in texts.items():
            group = where.split(":")[0]
            if group != last:
                lines.append(("" if last is None else "\n") + f"/* {group} */")
                last = group
            lines.append(f"{quoted(key)} = {quoted(english)};")
        (folder / name).write_text("\n".join(lines) + "\n")
        print(f"{(folder / name).relative_to(ROOT)}: {len(texts)} texts, in English")


def main() -> None:
    """Run the command given on the command line; anything else prints the usage."""
    match sys.argv[1:]:
        case ["check", *arguments]:
            orders = [arg for arg in arguments if arg in ("--asc", "--desc")]
            names = [arg for arg in arguments if arg not in orders]
            if len(orders) > 1 or any(name.startswith("-") for name in names):
                sys.exit(__doc__)
            check(names or languages(), orders[0] if orders else None)
        case ["new", language]:
            new(language)
        case _:
            sys.exit(__doc__)


main()
