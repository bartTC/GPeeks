"""Run the Justfile menus in a temporary project with no app or npm packages."""

import os
import re
import shutil
import subprocess
from pathlib import Path
from typing import Literal

import pytest

ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="module")
def project(tmp_path_factory: pytest.TempPathFactory) -> Path:
    """Copy the Justfiles into a temporary project with stub recipes, shared by all tests."""
    project = tmp_path_factory.mktemp("project")
    shutil.copytree(ROOT / "Just", project / "Just")
    # Print the arguments that would reach each recipe, including spaces in filters.
    recipes = (
        "_companion_preview",
        "_companion_build",
        "_companion_test",
        "_companion_screenshots",
        "_companion_format",
        "_mac_run-language",
        "_mac_test-app",
        "_mac_ui",
        "_mac_screenshots",
        "_mac_screenshot-window",
        "_website_test",
        "_gpx_fixture",
        "_gpx_parity",
        "_skill_zip",
        "_repo_worktree",
        "_release_dmg-window",
        "_release_publish",
        "_repo_clean",
    )
    stubs = "".join(
        f'\n[private]\n[positional-arguments]\n{name} *args:\n    @printf "%s\\n" {name} "$@"\n'
        for name in recipes
    )
    (project / "Justfile").write_text(
        "set allow-duplicate-recipes\n" + (ROOT / "Justfile").read_text() + stubs
    )
    return project


def menu(
    cwd: Path,
    *args: str,
    width: int = 120,
    color: bool | Literal["disabled"] = False,
    status: int = 0,
    command: str = "companion",
) -> str:
    """
    Run just in the folder of a project and return its stdout.

    A run that is expected to fail returns stderr instead. A color of
    "disabled" sets NO_COLOR.
    """
    env = dict(os.environ, COLUMNS=str(width), TERM="xterm-256color")
    for key in ("COLORTERM", "NO_COLOR", "FORCE_COLOR", "TTY_COMPATIBLE"):
        env.pop(key, None)
    if color:
        env["FORCE_COLOR"] = "1"
    if color == "disabled":
        env["NO_COLOR"] = "1"
    result = subprocess.run(
        ["just", *([command] if command else []), *args],
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == status, result.stderr
    return result.stderr if status else result.stdout


def test_help_without_app(project: Path) -> None:
    """Show every companion command, with or without the word help."""
    help_text = menu(project)
    assert menu(project, "help") == help_text
    assert "\033" not in help_text
    for name in (
        "run",
        "sim",
        "fonts",
        "ngrok",
        "build",
        "test fast",
        "test browser",
        "test watch",
        "test setup",
        "screenshots",
        "format",
    ):
        assert "just companion " + name in help_text


def test_help_for_an_intermediate_command(project: Path) -> None:
    """Show only the subcommands of a group, under its usage line."""
    output = menu(project, "help", "translation", command="mac")
    assert menu(project, "translation", command="mac") == output
    assert "just mac translation <command> [arguments]" in output
    assert "just mac translation check [languages...]" in output
    assert "just mac translation new <language>" in output
    assert "just mac run" not in output
    assert "just mac screenshots" not in output


def test_help_for_a_runnable_parent(project: Path) -> None:
    """Show a runnable parent's own usage along with its subcommands."""
    output = menu(project, "help", "test")
    assert "just companion test [all]" in output
    assert "just companion test fast" in output
    assert "just companion test browser [filters...]" in output
    assert "just companion build" not in output
    build = menu(project, "help", "build", command="mac")
    assert "Build and sign GPeeks.app" in build
    assert "just mac build test" in build
    assert "just mac ui" not in build


def test_help_for_one_command(project: Path) -> None:
    """Show the usage and description of one subcommand and nothing else."""
    check = menu(project, "help", "translation", "check", command="mac")
    assert (
        " ".join(check.split()) == "just mac translation check [languages...] "
        "Compare translations with the English source. "
        "Pass e.g. de fr or sort with --asc or --desc."
    )
    assert max(map(len, check.splitlines())) <= 80
    new = menu(project, "help", "translation", "new", command="mac")
    assert "just mac translation new <language>" in new
    assert "translation check" not in new


def test_command_help_uses_the_longest_match_without_running_it(project: Path) -> None:
    """Print help for the longest matching command without running it."""
    output = menu(project, "help", "test", "browser")
    assert "just companion test browser [filters...]" in output
    assert "Test the built app in WebKit." in output
    assert "just companion test [all]" not in output
    assert "_companion_test" not in output
    run = menu(project, "help", "run", width=48)
    assert "just companion run [ngrok]" in run
    assert "Ctrl+C" in run
    assert max(map(len, run.splitlines())) <= 48


def test_terminal_colors(project: Path) -> None:
    """Color the menu only on request, and drop the colors with NO_COLOR."""
    output = menu(project, color=True)
    assert "\033[1;36mrun\033" in output
    assert "\033[38;5;248mStart Companion" in output
    assert "[ngrok]" in output
    assert menu(project, color="disabled") == menu(project)


def test_groups(project: Path) -> None:
    """List the groups in order and show only the commands of the requested group."""
    headings = [
        line.split(" ─")[0] for line in menu(project).splitlines() if " ─" in line
    ]
    assert headings == ["Build", "Test"]
    build = menu(project, "help", "build")
    assert "just companion build sim" in build
    assert "just companion format" not in build
    assert "just companion run" not in build


@pytest.mark.parametrize("width", [48, 112, 240])
def test_wrapping_and_paragraphs(project: Path, width: int) -> None:
    """Wrap descriptions within the width and indent them under the command."""
    lines = menu(project, width=width).splitlines()
    assert max(map(len, lines)) <= width
    first = next(i for i, line in enumerate(lines) if "Start Companion" in line)
    end = next(i for i, line in enumerate(lines) if "just companion sim " in line)
    column = lines[first].index("Start")
    assert column == (4 if width == 48 else 51)
    for line in lines[first + 1 : end]:
        assert len(line) - len(line.lstrip()) == column
    detail = menu(project, "help", "run", width=width).splitlines()
    assert max(map(len, detail)) <= width
    start = next(i for i, line in enumerate(detail) if "Start Companion" in line)
    stop = next(i for i, line in enumerate(detail) if "Ctrl+C" in line)
    assert "" in detail[start:stop]
    if width == 240:
        longest = max(len(line[column:]) for line in lines if line.startswith(" "))
        assert 70 < longest <= 80


def test_errors_show_help(project: Path) -> None:
    """Print the matching usage line and exit with status 2 after a bad argument."""
    for args, usage in [
        (("typo",), "just companion <command>"),
        (("help", "typo"), "just companion help <command|group>"),
        (("format", "typo"), "just companion format"),
        (("build", "typo"), "just companion build"),
    ]:
        error = menu(project, *args, status=2)
        assert "typo" in error
        assert usage in error


def test_forwarding(project: Path) -> None:
    """Pass the arguments of each command to its recipe unchanged and in order."""
    for command, recipe, *args in [
        ("run", "_companion_preview", "ngrok"),
        ("sim", "_companion_preview"),
        ("fonts", "_companion_preview", "ngrok"),
        ("ngrok", "_companion_preview", "sim"),
        ("ngrok", "_companion_preview", "sim", "fonts"),
        ("fonts", "_companion_preview", "ngrok", "sim"),
        ("sim", "_companion_preview", "fonts", "ngrok"),
        ("build", "_companion_build", "sim"),
        ("test", "_companion_test", "browser", "-t", "two words"),
        ("screenshots", "_companion_screenshots", "se", "timeline"),
        ("format", "_companion_format"),
    ]:
        prefix = [recipe, command] if recipe == "_companion_preview" else [recipe]
        assert menu(project, command, *args).splitlines() == prefix + args


def test_overview_expanded_and_tree(project: Path) -> None:
    """Show every menu and example in the overview, expanded help and tree."""
    overview = menu(project, command="")
    expanded = menu(project, command="help")
    tree = menu(project, "--tree", command="default")
    assert "just mac benchmark file <file>" in expanded
    assert "Run all checks except the WebKit browser tests." in expanded
    assert "just help" in overview
    assert "just completions <fish|zsh>" in overview
    assert "just default" not in overview
    assert "test browser" not in overview
    for group in ("Applications", "Development", "Distribution"):
        assert group in overview
        assert group in tree
    for name, example in [
        ("mac", "run-language <language> [file]"),
        ("companion", "fonts [ngrok]"),
        ("website", "logs [lines]"),
        ("gpx", "open <name>"),
        ("skill", "zip"),
        ("repo", "worktree <name>"),
        ("release", "publish <version>"),
    ]:
        assert f"just {name} {example}" in expanded
        assert "just " + name in overview
        assert "just " + name in tree
        assert example in tree
        assert f"just {name} {example}" in menu(project, command=name)
    assert re.search(r"benchmark\n[ │├─└]+file <file>", tree)
    assert "_companion_preview" not in tree
    assert "_companion_build" not in tree
    assert "├" in tree
    assert "\033" not in tree
    assert "\033" in menu(project, command="help", color=True)


def test_completion_scripts(project: Path) -> None:
    """Emit fish and zsh completion scripts without private or internal recipes."""
    for shell in ("fish", "zsh"):
        script = menu(project, shell, command="completions")
        assert "Run all checks except the WebKit browser tests." in script
        assert "_companion_preview" not in script
        assert "_companion_build" not in script
    error = menu(project, "unknown", command="completions", status=2)
    assert "fish" in error
    assert "zsh" in error


def root_completions(output: str, separator: str) -> str:
    """Check the top-level completions and return the output after the ---."""
    root, rest = output.split("---\n", 1)
    assert sorted(line.split(separator, 1)[0] for line in root.splitlines()) == sorted(
        [
            "mac",
            "companion",
            "website",
            "gpx",
            "skill",
            "repo",
            "release",
            "help",
            "test",
            "completions",
        ]
    )
    assert "Build, run and test GPeeks for Mac." in root
    return rest


@pytest.mark.skipif(not shutil.which("fish"), reason="Fish is not installed")
def test_fish_completion(project: Path, tmp_path: Path) -> None:
    """Complete commands, recipes and options in fish, inside and outside a project."""
    script = menu(project, "fish", command="completions")
    (tmp_path / "Justfile").write_text("elsewhere:\n    @echo elsewhere\n")
    result = subprocess.run(
        ["fish", "--no-config"],
        cwd=project,
        env=dict(os.environ, OTHER=str(tmp_path)),
        input=script
        + r"""
complete -C 'just '
echo ---
complete -C 'just compa'
complete -C 'just --vers'
complete -C 'just mac run Justf'
cd Just
complete -C 'just companion test '
complete -C 'just mac help co'
complete -C 'just mac coverage h'
complete -C 'just companion sim ngrok '
complete -C 'just companion format co'
complete -C 'just companion run ngrok co'
complete -C 'just mac coverage html co'
complete -C 'just completions z'
cd "$OTHER"
complete -C 'just else'
complete -C 'just companion test bro'
""",
        text=True,
        capture_output=True,
        check=True,
        timeout=15,
    )
    assert result.stderr == ""
    assert "fast\tRun all checks except the WebKit browser tests." in result.stdout
    rest = root_completions(result.stdout, "\t")
    values = [line.split("\t")[0] for line in rest.splitlines()]
    assert sorted(values) == sorted(
        [
            "companion",
            "--version",
            "Justfile",
            "all",
            "browser",
            "fast",
            "setup",
            "watch",
            "coverage",
            "html",
            "fonts",
            "zsh",
            "elsewhere",
        ]
    )


@pytest.mark.skipif(not shutil.which("fish"), reason="Fish is not installed")
def test_fish_autoload(project: Path, tmp_path: Path) -> None:
    """Install fish completions that follow each checkout's Justfile and leave other files alone."""
    home = tmp_path
    other = home / "other checkout"
    other.mkdir()
    shutil.copy(project / "Justfile", other)
    shutil.copytree(project / "Just", other / "Just")
    mac = other / "Just/Justfile.mac"
    mac.write_text(mac.read_text().replace("[run]", "[launch]"))
    env = dict(
        os.environ,
        XDG_DATA_HOME=str(home / "data"),
        XDG_CONFIG_HOME=str(home / "config"),
        OTHER=str(other),
    )
    # Keep mise shims on PATH working with Fish's temporary data directory.
    for kind, fallback in (("DATA", ".local/share"), ("CONFIG", ".config")):
        base = os.environ.get(f"XDG_{kind}_HOME") or Path.home() / fallback
        env.setdefault(f"MISE_{kind}_DIR", str(Path(base) / "mise"))

    def install(action: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["just", "completions", "fish", action],
            cwd=project,
            env=env,
            text=True,
            capture_output=True,
            timeout=30,
            check=False,
        )

    def fresh_shell(commands: str) -> list[str]:
        result = subprocess.run(
            ["fish", "-c", commands],
            cwd=project,
            env=env,
            text=True,
            capture_output=True,
            timeout=15,
            check=True,
        )
        assert result.stderr == ""
        return [line.split("\t")[0] for line in result.stdout.splitlines()]

    result = install("--install")
    assert result.returncode == 0, result.stderr
    assert install("--install").returncode == 0
    assert sorted(fresh_shell('complete -C "just "')) == sorted(
        [
            "mac",
            "companion",
            "website",
            "gpx",
            "skill",
            "repo",
            "release",
            "help",
            "test",
            "completions",
        ]
    )
    assert fresh_shell('complete -C "just mac ru"') == ["run", "run-language"]
    assert fresh_shell(r"""
complete -C 'just companion test br'
complete -C 'just --vers'
complete -C 'just mac run Justf'
complete -C 'just companion format co'
cd "$OTHER/Just"
complete -C 'just mac lau'
string replace '[launch]' '[startup]' < Justfile.mac > edited
mv edited Justfile.mac
complete -C 'just mac sta'
cd ../..
echo 'other-project:' > Justfile
complete -C 'just other-pro'
""") == ["browser", "--version", "Justfile", "launch", "startup", "other-project"]
    assert install("--uninstall").returncode == 0
    target = home / "data/fish/vendor_completions.d/just.fish"
    assert not target.exists()
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text("# existing completion\n")
    assert install("--install").returncode != 0
    assert target.read_text() == "# existing completion\n"


@pytest.mark.skipif(not shutil.which("zsh"), reason="Zsh is not installed")
def test_zsh_completion(project: Path) -> None:
    """Complete commands and recipes in zsh and list their descriptions."""
    script = menu(project, "zsh", command="completions")
    # A group-writable directory on fpath normally triggers an interactive prompt.
    extra = project / "site-functions"
    extra.mkdir()
    extra.chmod(0o775)
    result = subprocess.run(
        ["zsh", "-f"],
        cwd=project,
        input='fpath+=("$PWD/site-functions")\nautoload -Uz compinit; compinit -i -D\n'
        + script
        + r"""
_describe() { print -rl -- "${(@P)2}" }
cd Just
words=(just ''); CURRENT=2
${_comps[just]}
print -r -- ---
words=(just website test ''); CURRENT=4
${_comps[just]}
words=(just companion build ''); CURRENT=4
${_comps[just]}
words=(just mac help ''); CURRENT=4
${_comps[just]}
""",
        text=True,
        capture_output=True,
        check=False,
        timeout=15,
    )
    assert result.returncode == 0, result.stderr
    assert result.stderr == ""
    root_completions(result.stdout, ":")
    assert "live:Run unit and browser tests" in result.stdout
    assert "sim:Build the standalone simulator" in result.stdout
    assert "translation:" in result.stdout
    assert "publish:" not in result.stdout


def test_the_release_menu_lists_publish(project: Path) -> None:
    """Show the publish command in the release menu."""
    assert "just release publish" in menu(project, command="release")


@pytest.mark.parametrize(
    ("name", "args", "expected"),
    [
        (
            "mac",
            ("run-language", "de", "My ride.gpx"),
            ["_mac_run-language", "de", "My ride.gpx"],
        ),
        ("mac", ("build", "test"), ["_mac_test-app"]),
        ("mac", ("ui", "help"), ["_mac_ui", "help"]),
        (
            "mac",
            ("run-language", "de", "--help"),
            ["_mac_run-language", "de", "--help"],
        ),
        ("mac", ("screenshot-window", "map"), ["_mac_screenshot-window", "map"]),
        ("mac", ("screenshots", "window"), ["_mac_screenshots", "window"]),
        ("website", ("test",), ["_website_test"]),
        (
            "website",
            ("test", "all", "-t", "two words"),
            ["_website_test", "all", "-t", "two words"],
        ),
        (
            "website",
            ("test", "live", "-t", "two words"),
            ["_website_test", "live", "-t", "two words"],
        ),
        ("gpx", ("list",), ["_gpx_fixture"]),
        ("gpx", ("parity", "swift"), ["_gpx_parity", "swift"]),
        ("skill", ("zip",), ["_skill_zip"]),
        ("repo", ("worktree", "example"), ["_repo_worktree", "example"]),
        ("release", ("dmg", "window"), ["_release_dmg-window"]),
        ("release", ("publish", "1.2.3"), ["_release_publish", "1.2.3"]),
        ("release", ("1.2",), ["_release_publish", "1.2"]),
    ],
)
def test_other_menus(
    project: Path, name: str, args: tuple[str, ...], expected: list[str]
) -> None:
    """Forward the arguments of each group's commands to the right recipe."""
    assert menu(project, *args, command=name).splitlines() == expected


@pytest.mark.parametrize(
    ("name", "args", "reason"),
    [
        ("mac", ("run-language",), "Missing required argument <language>"),
        (
            "mac",
            ("run-language", "de", "file.gpx", "clean"),
            'Unexpected argument "clean"',
        ),
        ("gpx", ("open",), "Missing required argument <name>"),
        ("release", ("publish",), "Missing required argument <version>"),
        ("release", ("publish", "1.2", "clean"), 'Unexpected argument "clean"'),
        ("release", ("typo",), "Unknown command"),
        ("website", ("test", "lightbox"), "Unknown command"),
        ("companion", ("-h",), "Unknown command"),
        ("companion", ("format", "--help"), 'Unexpected argument "--help"'),
    ],
)
def test_invalid_arguments_never_start_another_recipe(
    project: Path, name: str, args: tuple[str, ...], reason: str
) -> None:
    """Reject missing or extra arguments with status 2 before any recipe starts."""
    assert reason in menu(project, *args, command=name, status=2)


def test_the_test_of_everything_takes_no_arguments(project: Path) -> None:
    """Reject an argument to just test with status 2, and start no test and no other recipe."""
    started = project / "started"
    tool = project / "Tools/publish.py"
    tool.parent.mkdir(exist_ok=True)
    tool.write_text(f'#!/bin/sh\ntouch "{started}"\n')
    tool.chmod(0o755)
    for args in (("skill",), ("Tests/test_skill.py",), ("-k", "name")):
        error = menu(project, *args, command="test", status=2)
        assert "just test" in error, args
        assert not started.exists(), args
    assert "just test [" not in menu(project, command="")
    menu(project, command="test")
    assert started.exists()


def test_swift_filter_reaches_the_tool_as_one_argument(project: Path) -> None:
    """Pass a filter containing spaces to swift test as a single argument."""
    swift = project / "swift"
    swift.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
    swift.chmod(0o755)
    env = dict(os.environ, PATH=f"{project}:{os.environ['PATH']}")
    result = subprocess.run(
        ["just", "mac", "test", "--filter", "two words"],
        cwd=project,
        env=env,
        capture_output=True,
        text=True,
        check=True,
        timeout=30,
    )
    assert result.stdout.splitlines() == ["test", "--filter", "two words"]


def test_imported_menu_in_another_project(tmp_path: Path) -> None:
    """Show and run a menu imported from another project's Justfile, including nested names."""
    base = tmp_path
    (base / "Justfile").write_text("import 'Just/Justfile.docs'\n")
    (base / "Just").mkdir()
    (base / "Just/Justfile.docs").write_text(
        """[positional-arguments]
[script("just-more")]
docs *args:
    [build]
    recipe = "render html"
    help = "Build the manual."

    [build.pdf]
    recipe = "render pdf"
    help = "Create a PDF."

    [build.print.proof]
    recipe = "render proof"
    help = "Preview the print layout."

    [build.printer.list]
    recipe = "render printers"
    help = "List printers."

[private]
render kind:
    @echo {{kind}}
"""
    )
    help_text = menu(base, command="docs")
    assert "just docs build pdf" in help_text
    assert "Create a PDF." in help_text
    branch = menu(base, "help", "build", "print", command="docs")
    assert "just docs build print proof" in branch
    assert "printer" not in branch
    assert "build pdf" not in branch
    assert menu(base, "build", command="docs") == "html\n"
    assert menu(base, "build", "pdf", command="docs") == "pdf\n"
