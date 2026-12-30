"""Run just repo test upgrade: what Tools/upgrade.py makes of pinned versions, with npm and the network faked."""

import json
import runpy
from pathlib import Path
from unittest.mock import patch

import pytest

ROOT = Path(__file__).resolve().parents[1]
TOOL = runpy.run_path(str(ROOT / "Tools/upgrade.py"))

# Tabs as in Website/package.json, and a script that has the name of a package.
PACKAGE = """{
\t"scripts": {
\t\t"astro": "astro"
\t},
\t"dependencies": {
\t\t"astro": "^7.4.14",
\t\t"sharp": "^0.35.6"
\t},
\t"devDependencies": {
\t\t"@types/node": "24.19.5",
\t\t"playwright": "1.65.2",
\t\t"typescript": "~6.0.0"
\t}
}
"""

HOOKS = """repos:
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v6.0.0
    hooks:
      - id: check-json
  - repo: local
    hooks:
      - id: oxfmt
        additional_dependencies: ['oxfmt@0.84.0']
  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.17.8
    hooks:
      - id: ruff-check
"""

OUTDATED = {
    "astro": {"current": "7.4.14", "wanted": "7.5.5", "latest": "7.5.5"},
    "@types/node": {"current": "24.19.5", "wanted": "24.19.5", "latest": "26.6.12"},
    "playwright": {"current": "1.65.2", "wanted": "1.65.2", "latest": "1.66.1"},
    "typescript": {"current": "6.0.3", "wanted": "6.0.3", "latest": "7.1.2"},
    # Not in package.json: a package of a package.
    "svgo": {"current": "4.1.0", "wanted": "4.1.0", "latest": "5.0.0"},
}


class Npm:
    """Answer the commands of the tool as npm, pre-commit and git would, and keep them."""

    def __init__(self, root: Path) -> None:
        """Start with no command seen."""
        self.root = root
        self.commands: list[list[str]] = []

    def __call__(self, *command: str, **_options: object) -> str:
        """Keep the command and give the answer it would print."""
        self.commands.append(list(command))
        answer = ""
        if command[:2] == ("npm", "outdated"):
            answer = json.dumps(OUTDATED)
        elif command[:3] == ("npm", "view", "@types/node@24"):
            answer = json.dumps(["24.19.5", "24.20.0", "24.20.1"])
        elif command[:3] == ("npm", "view", "typescript@6"):
            answer = json.dumps(["6.0.2", "6.0.3"])
        elif command[:3] == ("npm", "view", "oxfmt"):
            answer = json.dumps(["0.85.0"])
        elif command[:3] == ("npm", "view", "rust-just"):
            answer = json.dumps(["1.60.0"])
        elif command[:2] == ("npm", "audit"):
            answer = json.dumps(
                {"metadata": {"vulnerabilities": {"high": 8, "moderate": 3, "low": 0}}}
            )
        elif command[:2] == ("pre-commit", "autoupdate"):
            file = self.root / ".pre-commit-config.yaml"
            file.write_text(file.read_text().replace("v0.17.8", "v0.18.1"))
        elif command[:2] == ("git", "ls-remote"):
            answer = "abc\trefs/tags/v5\nabc\trefs/tags/v5.0.1\nabc\trefs/tags/v6\n"
        return answer


@pytest.fixture
def checkout(tmp_path: Path) -> Path:
    """Make a folder with the files of a checkout that the tool reads and writes."""
    for folder in ("Website", "Companion"):
        (tmp_path / folder).mkdir()
        (tmp_path / folder / "package.json").write_text(PACKAGE)
    (tmp_path / ".pre-commit-config.yaml").write_text(HOOKS)
    (tmp_path / "Tools").mkdir()
    (tmp_path / "Tools/pytest").write_text("uv run --with 'pytest>=9.2,<10' python\n")
    (tmp_path / ".github/workflows").mkdir(parents=True)
    (tmp_path / ".github/workflows/test.yml").write_text(
        "- uses: actions/checkout@v5\n- run: npm install --global rust-just@1\n"
    )
    return tmp_path


@pytest.mark.parametrize(
    ("spec", "version", "expected"),
    [
        ("^7.4.14", "7.5.5", "^7.5.5"),
        ("~6.0.0", "7.1.2", "~7.1.2"),
        ("1.65.2", "1.66.1", "1.66.1"),
        # No version to replace: a range that names a place instead.
        ("file:../shared", "2.0.0", "file:../shared"),
    ],
)
def test_a_new_version_keeps_the_kind_of_range(
    spec: str, version: str, expected: str
) -> None:
    """Put the version behind the same ^ or ~, or behind neither."""
    assert TOOL["respec"](spec, version) == expected


def test_only_the_named_packages_change_in_package_json() -> None:
    """Change one line of the packages; the script of the same name and the tabs stay."""
    expected = PACKAGE.replace('"astro": "^7.4.14"', '"astro": "^7.5.5"')
    assert TOOL["rewrite"](PACKAGE, {"astro": "^7.5.5"}) == expected


def test_packages_go_to_the_newest_version_and_held_ones_stay_in_their_major(
    checkout: Path,
) -> None:
    """Raise two packages, hold @types/node to 24 and TypeScript to 6, and fetch WebKit."""
    npm = Npm(checkout)
    folder = checkout / "Website"
    with patch.dict(TOOL["upgrade_packages"].__globals__, run=npm):
        changes, _ = TOOL["upgrade_packages"](folder)
    assert changes == [
        ("@types/node", "24.19.5", "24.20.1"),
        ("astro", "^7.4.14", "^7.5.5"),
        ("playwright", "1.65.2", "1.66.1"),
        ("typescript", "~6.0.0", "~6.0.3"),
    ]
    package = json.loads((folder / "package.json").read_text())
    assert package["dependencies"] == {"astro": "^7.5.5", "sharp": "^0.35.6"}
    assert package["scripts"] == {"astro": "astro"}
    assert npm.commands == [
        ["npm", "install"],
        ["npm", "outdated", "--json"],
        ["npm", "view", "@types/node@24", "version", "--json"],
        ["npm", "view", "typescript@6", "version", "--json"],
        ["npm", "update"],
        ["node_modules/.bin/playwright", "install", "webkit"],
    ]


def test_hooks_are_listed_before_and_after(checkout: Path) -> None:
    """List each hook repository and oxfmt, changed or not, and write the new oxfmt."""
    npm = Npm(checkout)
    file = checkout / ".pre-commit-config.yaml"
    with patch.dict(TOOL["upgrade_hooks"].__globals__, run=npm, HOOKS=file):
        changes = TOOL["upgrade_hooks"]()
    assert changes == [
        ("pre-commit-hooks", "v6.0.0", "v6.0.0"),
        ("ruff-pre-commit", "v0.17.8", "v0.18.1"),
        ("oxfmt", "0.84.0", "0.85.0"),
    ]
    assert "additional_dependencies: ['oxfmt@0.85.0']" in file.read_text()


def test_major_versions_are_found_where_they_are_held() -> None:
    """Read a range of uv, a version of an npm install and the tag of an action."""
    files = {
        "Tools/pytest": "uv run --with 'pytest>=9.2,<10' python",
        "test.yml": "- uses: actions/checkout@v5\n- run: npm install --global rust-just@1\n",
    }
    assert TOOL["bounds"](files) == [
        ("action", "actions/checkout", 5, "test.yml"),
        ("npm", "rust-just", 1, "test.yml"),
        ("pypi", "pytest", 9, "Tools/pytest"),
    ]


def test_the_run_raises_packages_first_and_commits_nothing(checkout: Path) -> None:
    """Raise package.json before the hooks, report both and the newer majors, and commit nothing."""
    npm = Npm(checkout)
    steps = []
    with patch.dict(
        TOOL["upgrade"].__globals__,
        run=npm,
        ROOT=checkout,
        HOOKS=checkout / ".pre-commit-config.yaml",
        # pytest 10 is out, so the 9 of Tools/pytest is behind.
        fetch=lambda _url: {"info": {"version": "10.1.0"}},
    ):
        report = TOOL["upgrade"](steps.append)
    started = [" ".join(command[:2]) for command in npm.commands]
    assert started.index("pre-commit autoupdate") > max(
        at for at, command in enumerate(started) if command == "npm update"
    )
    assert "git commit" not in started
    assert "git add" not in started
    assert len(steps) == 5
    assert list(report.packages) == ["Website", "Companion"]
    assert ("astro", "^7.4.14", "^7.5.5") in report.packages["Companion"]
    assert report.hooks[1] == ("ruff-pre-commit", "v0.17.8", "v0.18.1")
    # rust-just 1 is the newest major, so it is not listed.
    assert sorted(report.behind) == [
        ("@types/node", 24, 26, ["Website/package.json", "Companion/package.json"]),
        ("actions/checkout", 5, 6, [".github/workflows/test.yml"]),
        ("pytest", 9, 10, ["Tools/pytest"]),
        ("typescript", 6, 7, ["Website/package.json", "Companion/package.json"]),
    ]
    assert report.audit == {
        "Website": {"high": 8, "moderate": 3},
        "Companion": {"high": 8, "moderate": 3},
    }
