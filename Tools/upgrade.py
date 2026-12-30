#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.15"
# dependencies = ["rich"]
# ///
"""
Raise the versions that the repository pins, and report what is left.

upgrade.py   first sets every package in Website/package.json and Companion/package.json to its
             newest version and installs it. Then come the single pins: the hooks of
             .pre-commit-config.yaml and the oxfmt that its formatter hooks install. Last it prints
             each version before and after, the places where a newer major version is out and what
             npm audit still finds. It commits nothing: just test says whether the new versions hold.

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
# Packages that stay in the major version they have. The report names a newer one.
HELD = (
    # Describes the Node of the workflows.
    "@types/node",
    # svelte-check 4 checks Svelte files under TypeScript 7 only as an experiment,
    # and only with a content mapper in tsconfig.json.
    "typescript",
)
SECTIONS = ("dependencies", "devDependencies")

SPEC = re.compile(r"^([\^~]?)(\d.*)$")
# One block of packages in a package.json, which is flat: no brace inside it.
SECTION = re.compile(rf'"(?:{"|".join(SECTIONS)})":\s*\{{[^}}]*\}}')
REV = re.compile(r"- repo: https://github\.com/[^/\s]+/([^/\s]+)\n\s+rev: (\S+)")
OXFMT = re.compile(r"(oxfmt@)(\d[\w.-]*)")
# pytest>=9.2,<10 as uv reads it: the package and the first major version that is left out.
PYTHON_BOUND = re.compile(r"([A-Za-z][\w-]*)>=[\d.]+,<(\d+)")
NPM_MAJOR = re.compile(r"npm install --global ([\w-]+)@(\d+)\b")
ACTION = re.compile(r"uses: ([\w-]+/[\w-]+)@v(\d+)\b")
MAJOR_TAG = re.compile(r"refs/tags/v(\d+)(?:\.\d+)*$", re.MULTILINE)

Change = tuple[str, str, str]
LEVELS = ("critical", "high", "moderate", "low")


class Behind(NamedTuple):
    """A package held to a major version below the newest one."""

    name: str
    held: int
    newest: int
    places: list[str]


class Report(NamedTuple):
    """What a run changed and what it left."""

    packages: dict[str, list[Change]]
    hooks: list[Change]
    behind: list[Behind]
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


def bounds(files: dict[str, str]) -> list[tuple[str, str, int, str]]:
    """Find the major versions that files hold a package to: kind, package, major, file."""
    found = set()
    for path, text in files.items():
        for name, limit in PYTHON_BOUND.findall(text):
            found.add(("pypi", name, int(limit) - 1, path))
        for name, version in NPM_MAJOR.findall(text):
            found.add(("npm", name, int(version), path))
        for name, version in ACTION.findall(text):
            found.add(("action", name, int(version), path))
    return sorted(found)


def newest_major(kind: str, name: str) -> int:
    """Ask PyPI, npm or GitHub for the newest major version of a package or an action."""
    if kind == "pypi":
        return major(fetch(f"https://pypi.org/pypi/{name}/json")["info"]["version"])
    if kind == "npm":
        return major(newest(name))
    tags = run("git", "ls-remote", "--tags", f"https://github.com/{name}")
    return max(int(number) for number in MAJOR_TAG.findall(tags))


def pinned_files() -> dict[str, str]:
    """Read the files that hold a package to a major version, by their path in the repository."""
    paths = [*ROOT.glob("Tools/*"), *ROOT.glob(".github/workflows/*.yml")]
    return {
        str(path.relative_to(ROOT)): path.read_text()
        for path in sorted(paths)
        if path.is_file() and path.name != pathlib.Path(__file__).name
    }


def newer_majors(outdated: dict[str, dict]) -> list[Behind]:
    """List the places that hold a package to a major version below the newest one."""
    places: dict[tuple[str, int, int], list[str]] = {}
    newest_of: dict[tuple[str, str], int] = {}
    for kind, name, version, path in bounds(pinned_files()):
        if (kind, name) not in newest_of:
            newest_of[kind, name] = newest_major(kind, name)
        places.setdefault((name, version, newest_of[kind, name]), []).append(path)
    for folder, packages in outdated.items():
        for name in HELD:
            if state := packages.get(name):
                key = (name, major(state["current"]), major(state["latest"]))
                places.setdefault(key, []).append(f"{folder}/package.json")
    return [
        Behind(name, held, latest, paths)
        for (name, held, latest), paths in places.items()
        if latest > held
    ]


def audit(folder: pathlib.Path) -> dict[str, int]:
    """Count what npm audit finds in a folder, by severity."""
    # npm audit ends with status 1 when it finds something.
    report = json.loads(run("npm", "audit", "--json", cwd=folder, check=False))
    counts = report["metadata"]["vulnerabilities"]
    return {level: counts[level] for level in LEVELS if counts.get(level)}


def upgrade(say: Callable[[str], None]) -> Report:
    """Raise the packages, then the single pins, and gather the report."""
    packages = {}
    outdated = {}
    for name in FOLDERS:
        say(f"Raising the packages of {name}")
        packages[name], outdated[name] = upgrade_packages(ROOT / name)
    say("Raising the hooks")
    hooks = upgrade_hooks()
    say("Looking for newer major versions")
    behind = newer_majors(outdated)
    say("Asking npm audit")
    return Report(
        packages, hooks, behind, {name: audit(ROOT / name) for name in FOLDERS}
    )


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
    """Print the report: the packages, the hooks, the newer majors and npm audit."""
    for folder, rows in report.packages.items():
        show_changes(console, f"{folder}/package.json", rows, unchanged=False)
    show_changes(console, "Hooks", report.hooks, unchanged=True)
    if report.behind:
        table = titled(
            "Newer major versions, not raised", "Package", "Held at", "Newest", "Where"
        )
        for name, held, latest, places in report.behind:
            table.add_row(name, str(held), f"[yellow]{latest}[/]", "\n".join(places))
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
