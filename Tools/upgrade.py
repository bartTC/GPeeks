#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.15"
# dependencies = ["rich"]
# ///
"""
Raise every version that the repository names, and report what was raised.

upgrade.py   first sets every package in Website/package.json and Companion/package.json to its
             newest version and installs it. Then come the other places: the hooks of
             .pre-commit-config.yaml and the oxfmt that its formatter hooks install, and the versions
             that the tools and workflows name: the major one of a package of uv or of npm, and
             the tag of an action, which is its major tag where the action has one.
             Last it prints each version before and after, the packages in HELD with the reason
             they stay, and what npm audit still finds. It commits nothing: just test says whether
             the new versions hold.

The files are those of the repository; ROOT in the environment names another folder, for trying
it on copies. Tests/test_upgrade.py holds what is expected.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import urllib.request
from typing import TYPE_CHECKING, NamedTuple

if TYPE_CHECKING:
    from collections.abc import Callable

    from rich.console import Console
    from rich.table import Table

ROOT = pathlib.Path(
    os.environ.get("ROOT") or pathlib.Path(__file__).resolve().parent.parent
)
FOLDERS = ("Website", "Companion")
HOOKS = ROOT / ".pre-commit-config.yaml"
# Packages of package.json that stay in the major version they have, each with its reason.
HELD = {
    "typescript": "svelte-check 4 checks Svelte files under TypeScript 7 only as an experiment.",
}
SECTIONS = ("dependencies", "devDependencies")

SPEC = re.compile(r"^([\^~]?)(\d.*)$")
# One block of packages in a package.json, which is flat: no brace inside it.
SECTION = re.compile(rf'"(?:{"|".join(SECTIONS)})":\s*\{{[^}}]*\}}')
REV = re.compile(r"- repo: https://github\.com/[^/\s]+/([^/\s]+)\n\s+rev: (\S+)")
OXFMT = re.compile(r"(oxfmt@)(\d[\w.-]*)")
# pytest>=9.2,<10 as uv reads it: the package, the lowest version and the first major one left out.
PYTHON_RANGE = re.compile(r"([A-Za-z][\w-]*)>=([\d.]+),<(\d+)")
NPM_MAJOR = re.compile(r"(npm install --global ([\w-]+)@)(\d+)\b")
ACTION = re.compile(r"(uses: ([\w-]+/[\w-]+)@)(v\d+(?:\.\d+)*)")
VERSION_TAG = re.compile(r"refs/tags/(v\d+(?:\.\d+)*)$", re.MULTILINE)

Change = tuple[str, str, str]
LEVELS = ("critical", "high", "moderate", "low")


class Held(NamedTuple):
    """A package of HELD that has a newer major version."""

    name: str
    held: int
    newest: int
    reason: str


class Report(NamedTuple):
    """What a run changed and what it left."""

    packages: dict[str, list[Change]]
    hooks: list[Change]
    pins: list[Change]
    held: list[Held]
    audit: dict[str, dict[str, int]]


def run(*command: str, cwd: pathlib.Path = ROOT, check: bool = True) -> str:
    """Run a command and return what it prints."""
    done = subprocess.run(command, cwd=cwd, capture_output=True, text=True, check=False)
    if check and done.returncode != 0:
        sys.exit(f"{' '.join(command)}:\n{done.stderr.strip() or done.stdout}")
    return done.stdout


def fetch(url: str) -> dict:
    """Read a JSON document from an https address."""
    with urllib.request.urlopen(url, timeout=30) as answer:  # noqa: S310
        return json.load(answer)


def major(version: str) -> int:
    """Give the major version of 7.5.5 or v7.5.5 as a number."""
    return int(version.lstrip("v^~").split(".")[0])


def respec(spec: str, version: str) -> str:
    """Put a new version into a range of package.json, keeping its ^ or ~ or neither."""
    found = SPEC.match(spec)
    return f"{found.group(1)}{version}" if found else spec


def specs(text: str) -> dict[str, str]:
    """List the packages of a package.json with their ranges."""
    package = json.loads(text)
    return {
        name: spec
        for section in SECTIONS
        for name, spec in package.get(section, {}).items()
    }


def rewrite(text: str, changes: dict[str, str]) -> str:
    """Set new ranges in the text of a package.json and leave every other character as it is."""

    def section(block: re.Match[str]) -> str:
        found = block.group(0)
        for name, spec in changes.items():
            line = re.compile(rf'("{re.escape(name)}":\s*")[^"]*(")')
            found = line.sub(rf"\g<1>{spec}\g<2>", found)
        return found

    return SECTION.sub(section, text)


def newest(package: str) -> str:
    """Ask npm for the newest version of a package, or of a range such as oxfmt@0."""
    # npm answers with one version or with a list of them, oldest first.
    found = json.loads(run("npm", "view", package, "version", "--json"))
    return found[-1] if isinstance(found, list) else found


def upgrade_packages(folder: pathlib.Path) -> tuple[list[Change], dict]:
    """Raise the packages of one package.json; give the changes and what npm calls outdated."""
    file = folder / "package.json"
    text = file.read_text()
    old = specs(text)
    # npm outdated lists nothing for a package that is not installed.
    run("npm", "install", cwd=folder)
    # npm outdated ends with status 1 when it has something to list.
    outdated = json.loads(
        run("npm", "outdated", "--json", cwd=folder, check=False) or "{}"
    )
    new = {}
    for name, state in outdated.items():
        if name not in old:
            continue
        latest = state["latest"]
        if name in HELD:
            latest = newest(f"{name}@{major(state['current'])}")
        if respec(old[name], latest) != old[name]:
            new[name] = respec(old[name], latest)
    if new:
        file.write_text(rewrite(text, new))
    # Also without a new range: npm update brings what the ranges allow, down to the
    # packages of packages, which npm audit looks at.
    run("npm", "update", cwd=folder)
    if any("playwright" in name for name in new):
        # Each Playwright drives the WebKit of its own version only.
        run("node_modules/.bin/playwright", "install", "webkit", cwd=folder)
    return [(name, old[name], spec) for name, spec in sorted(new.items())], outdated


def revs(text: str) -> dict[str, str]:
    """List the hook repositories of the pre-commit configuration with their versions."""
    return dict(REV.findall(text))


def upgrade_hooks() -> list[Change]:
    """Raise the hooks and their oxfmt; give each version before and after."""
    old = HOOKS.read_text()
    run("pre-commit", "autoupdate")
    text = HOOKS.read_text()
    oxfmt = OXFMT.search(text)
    changes = [(name, rev, revs(text)[name]) for name, rev in revs(old).items()]
    if oxfmt:
        version = newest("oxfmt")
        HOOKS.write_text(OXFMT.sub(rf"\g<1>{version}", text))
        changes.append(("oxfmt", oxfmt.group(2), version))
    return changes


def numbers(tag: str) -> tuple[int, ...]:
    """Give v10.4.2 as (10, 4, 2), which sorts by number."""
    return tuple(int(number) for number in tag.lstrip("v").split("."))


def newest_tag(tags: list[str]) -> str:
    """Give the tag to name an action by: its newest major tag, or else its newest exact one."""
    exact = max(tags, key=numbers)
    # Not every action moves a tag such as v10 along with its releases:
    # astral-sh/setup-uv publishes exact tags only from version 8 on.
    moving = f"v{major(exact)}"
    return moving if moving in tags else exact


def newest_of(kind: str, name: str) -> str:
    """Ask PyPI, npm or GitHub for the newest version of a package, or tag of an action."""
    if kind == "pypi":
        return fetch(f"https://pypi.org/pypi/{name}/json")["info"]["version"]
    if kind == "npm":
        return newest(name)
    tags = run("git", "ls-remote", "--tags", f"https://github.com/{name}")
    return newest_tag(VERSION_TAG.findall(tags))


def raise_pins(
    text: str, latest: Callable[[str, str], str]
) -> tuple[str, list[Change]]:
    """Set each version that a text names to the newest one; give the text and the changes."""
    changes = []

    def python_range(found: re.Match[str]) -> str:
        name, lowest, limit = found.groups()
        version = latest("pypi", name)
        if major(version) < int(limit):
            return found.group(0)
        minor = ".".join(version.split(".")[:2])
        new = f">={minor},<{major(version) + 1}"
        changes.append((name, f">={lowest},<{limit}", new))
        return f"{name}{new}"

    def npm_major(found: re.Match[str]) -> str:
        start, name, old = found.groups()
        new = major(latest("npm", name))
        if new <= int(old):
            return found.group(0)
        changes.append((name, old, str(new)))
        return f"{start}{new}"

    def action(found: re.Match[str]) -> str:
        start, name, old = found.groups()
        new = latest("action", name)
        if new == old:
            return found.group(0)
        changes.append((name, old, new))
        return f"{start}{new}"

    text = PYTHON_RANGE.sub(python_range, text)
    text = NPM_MAJOR.sub(npm_major, text)
    text = ACTION.sub(action, text)
    return text, changes


def pinned_files() -> list[pathlib.Path]:
    """List the tools and workflows, which may name a major version."""
    paths = [*ROOT.glob("Tools/*"), *ROOT.glob(".github/workflows/*.yml")]
    return [
        path
        for path in sorted(paths)
        if path.is_file() and path.name != pathlib.Path(__file__).name
    ]


def upgrade_pins() -> list[Change]:
    """Raise the major versions in the tools and workflows; give each change once."""
    known: dict[tuple[str, str], str] = {}

    def latest(kind: str, name: str) -> str:
        if (kind, name) not in known:
            known[kind, name] = newest_of(kind, name)
        return known[kind, name]

    changes = []
    for path in pinned_files():
        try:
            text = path.read_text()
        except UnicodeDecodeError:
            continue
        new, found = raise_pins(text, latest)
        if new != text:
            path.write_text(new)
        changes += [change for change in found if change not in changes]
    return changes


def held(outdated: dict[str, dict]) -> list[Held]:
    """List the packages of HELD that have a newer major version, each once."""
    found = []
    for packages in outdated.values():
        for name, reason in HELD.items():
            if state := packages.get(name):
                entry = Held(
                    name, major(state["current"]), major(state["latest"]), reason
                )
                if entry.newest > entry.held and entry not in found:
                    found.append(entry)
    return found


def audit(folder: pathlib.Path) -> dict[str, int]:
    """Count what npm audit finds in a folder, by severity."""
    # npm audit ends with status 1 when it finds something.
    report = json.loads(run("npm", "audit", "--json", cwd=folder, check=False))
    counts = report["metadata"]["vulnerabilities"]
    return {level: counts[level] for level in LEVELS if counts.get(level)}


def upgrade(say: Callable[[str], None]) -> Report:
    """Raise the packages, then the other places, and gather the report."""
    packages = {}
    outdated = {}
    for name in FOLDERS:
        say(f"Raising the packages of {name}")
        packages[name], outdated[name] = upgrade_packages(ROOT / name)
    say("Raising the hooks")
    hooks = upgrade_hooks()
    say("Raising the tools and workflows")
    pins = upgrade_pins()
    say("Asking npm audit")
    audits = {name: audit(ROOT / name) for name in FOLDERS}
    return Report(packages, hooks, pins, held(outdated), audits)


def titled(title: str, *columns: str) -> Table:
    """Start a table of the report with its title and columns."""
    # rich is imported where it is used, so that the tests can load this file without it.
    from rich.table import Table  # noqa: PLC0415

    table = Table(title=title, title_justify="left", title_style="bold")
    for column in columns:
        table.add_column(column, overflow="fold")
    return table


def show_changes(
    console: Console, title: str, rows: list[Change], *, unchanged: bool
) -> None:
    """Print versions before and after; unchanged ones only where they are asked for."""
    table = titled(title, "Package", "Before", "After")
    for name, old, new in rows:
        if old != new:
            table.add_row(name, old, f"[green]{new}[/]")
        elif unchanged:
            table.add_row(name, old, "[dim]newest[/]")
    if table.row_count:
        console.print(table)
    else:
        console.print(f"[bold]{title}[/]\n[dim]Nothing to raise.[/]")
    console.print()


def show(console: Console, report: Report) -> None:
    """Print the report: what was raised, what is held and why, and npm audit."""
    for folder, rows in report.packages.items():
        show_changes(console, f"{folder}/package.json", rows, unchanged=False)
    show_changes(console, "Hooks", report.hooks, unchanged=True)
    show_changes(console, "Tools and workflows", report.pins, unchanged=False)
    if report.held:
        table = titled("Held, not raised", "Package", "Held at", "Newest", "Why")
        for name, version, latest, reason in report.held:
            table.add_row(name, str(version), f"[yellow]{latest}[/]", reason)
        console.print(table)
        console.print()
    console.print("[bold]npm audit[/]")
    for folder, counts in report.audit.items():
        found = ", ".join(f"{count} {level}" for level, count in counts.items())
        console.print(f"  {folder}: {found or 'nothing'}")
    console.print("\nNothing is committed. Run [bold]just test[/] before committing.")


def main() -> None:
    """Run the upgrade and print its report."""
    from rich.console import Console  # noqa: PLC0415

    console = Console(highlight=False)
    with console.status("") as status:
        report = upgrade(status.update)
    console.print()
    show(console, report)


if __name__ == "__main__":
    main()
