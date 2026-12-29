"""Run the Justfile menus in a temporary project with no app or npm packages."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import ClassVar, Literal

ROOT = Path(__file__).resolve().parents[1]


class MenuTests(unittest.TestCase):
    """Run the Justfile menus, completions and imports in temporary projects."""

    base: ClassVar[Path]

    @classmethod
    def setUpClass(cls) -> None:
        """Copy the Justfiles into a temporary project with stub recipes."""
        project = tempfile.TemporaryDirectory()
        cls.addClassCleanup(project.cleanup)
        cls.base = Path(project.name)
        shutil.copytree(ROOT / "Just", cls.base / "Just")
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
        (cls.base / "Justfile").write_text(
            "set allow-duplicate-recipes\n" + (ROOT / "Justfile").read_text() + stubs
        )

    def menu(
        self,
        *args: str,
        width: int = 120,
        color: bool | Literal["disabled"] = False,
        status: int = 0,
        command: str = "companion",
        cwd: Path | None = None,
    ) -> str:
        """
        Run just in the test project and return its stdout.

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
            cwd=cwd or self.base,
            env=env,
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        self.assertEqual(result.returncode, status, result.stderr)
        return result.stderr if status else result.stdout

    def test_help_without_app(self) -> None:
        """Show every companion command, with the same help for each help flag."""
        help_text = self.menu()
        for arg in ("help", "-h", "--help"):
            self.assertEqual(self.menu(arg), help_text)
        self.assertNotIn("\033", help_text)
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
            self.assertIn("just companion " + name, help_text)

    def test_help_for_an_intermediate_command(self) -> None:
        """Show only the subcommands of a group, under its usage line."""
        output = self.menu("translation", "-h", command="mac")
        self.assertEqual(self.menu("translation", "--help", command="mac"), output)
        self.assertIn("just mac translation <command> [arguments]", output)
        self.assertIn("just mac translation check [languages...]", output)
        self.assertIn("just mac translation new <language>", output)
        self.assertNotIn("just mac run", output)
        self.assertNotIn("Screenshots", output)

    def test_help_for_a_runnable_parent(self) -> None:
        """Show a runnable parent's own usage along with its subcommands."""
        output = self.menu("test", "--help")
        self.assertIn("just companion test [all]", output)
        self.assertIn("just companion test fast", output)
        self.assertIn("just companion test browser [filters...]", output)
        self.assertNotIn("just companion build", output)
        build = self.menu("build", "-h", command="mac")
        self.assertIn("Build and sign GPeeks.app", build)
        self.assertIn("just mac build test", build)
        self.assertNotIn("just mac ui", build)

    def test_help_for_one_command(self) -> None:
        """Show the usage and description of one subcommand and nothing else."""
        check = self.menu("translation", "check", "-h", command="mac")
        self.assertEqual(
            " ".join(check.split()),
            "just mac translation check [languages...] "
            "Compare translations with the English source. "
            "Pass e.g. de fr or sort with --asc or --desc.",
        )
        self.assertLessEqual(max(map(len, check.splitlines())), 80)
        self.assertEqual(
            self.menu("translation", "check", "de", "--help", command="mac"),
            check,
        )
        new = self.menu("translation", "new", "--help", command="mac")
        self.assertIn("just mac translation new <language>", new)
        self.assertNotIn("translation check", new)

    def test_command_help_uses_the_longest_match_without_running_it(self) -> None:
        """Print help for the longest matching command without running it."""
        output = self.menu("test", "browser", "-h")
        self.assertIn("just companion test browser [filters...]", output)
        self.assertIn("Test the built app in WebKit.", output)
        self.assertNotIn("just companion test [all]", output)
        self.assertNotIn("_companion_test", output)
        run = self.menu("run", "--help", width=48)
        self.assertIn("just companion run [ngrok]", run)
        self.assertIn("Ctrl+C", run)
        self.assertLessEqual(max(map(len, run.splitlines())), 48)

    def test_terminal_colors(self) -> None:
        """Color the menu only on request, and drop the colors with NO_COLOR."""
        output = self.menu(color=True)
        self.assertIn("\033[1;36mrun\033", output)
        self.assertIn("\033[38;5;248mStart Companion", output)
        self.assertIn("[ngrok]", output)
        self.assertEqual(self.menu(color="disabled"), self.menu())

    def test_groups(self) -> None:
        """List the groups in order and show only the commands of the requested group."""
        headings = [
            line.split(" ─")[0] for line in self.menu().splitlines() if " ─" in line
        ]
        self.assertEqual(
            headings,
            ["Preview", "Build", "Publishing", "Tests", "Screenshots", "Code Quality"],
        )
        build = self.menu("help", "build")
        self.assertIn("just companion build sim", build)
        self.assertNotIn("just companion format", build)
        self.assertNotIn("just companion run", build)

    def test_wrapping_and_paragraphs(self) -> None:
        """Wrap descriptions within the width and indent them under the command."""
        for width in (48, 112, 240):
            with self.subTest(width=width):
                lines = self.menu(width=width).splitlines()
                self.assertLessEqual(max(map(len, lines)), width)
                first = next(
                    i for i, line in enumerate(lines) if "Start Companion" in line
                )
                end = next(
                    i for i, line in enumerate(lines) if "just companion sim " in line
                )
                column = lines[first].index("Start")
                self.assertEqual(column, 4 if width == 48 else 51)
                self.assertIn("", lines[first:end])
                for line in lines[first + 1 : end]:
                    if line:
                        self.assertEqual(len(line) - len(line.lstrip()), column)
                self.assertIn("Ctrl+C", " ".join(lines[first:end]))
                if width == 240:
                    longest = max(
                        len(line[column:]) for line in lines if line.startswith(" ")
                    )
                    self.assertTrue(70 < longest <= 80)

    def test_errors_show_help(self) -> None:
        """Print the matching usage line and exit with status 2 after a bad argument."""
        for args, usage in [
            (("typo",), "just companion <command>"),
            (("help", "typo"), "just companion help <command|group>"),
            (("format", "typo"), "just companion format"),
            (("build", "typo"), "just companion build"),
        ]:
            error = self.menu(*args, status=2)
            self.assertIn("typo", error)
            self.assertIn(usage, error)

    def test_forwarding(self) -> None:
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
            self.assertEqual(self.menu(command, *args).splitlines(), prefix + args)

    def test_overview_expanded_and_tree(self) -> None:
        """Show every menu and example in the overview, expanded help and tree."""
        overview = self.menu(command="")
        expanded = self.menu(command="help")
        tree = self.menu("--tree", command="default")
        self.assertIn("just mac benchmark file <file>", expanded)
        self.assertIn("Run all checks except the WebKit browser tests.", expanded)
        self.assertIn("just help", overview)
        self.assertIn("just completions <fish|zsh>", overview)
        self.assertNotIn("just default", overview)
        self.assertNotIn("test browser", overview)
        for group in ("Applications", "Development", "Distribution"):
            self.assertIn(group, overview)
            self.assertIn(group, tree)
        for name, example in [
            ("mac", "run-language <language> [file]"),
            ("companion", "fonts [ngrok]"),
            ("website", "test live [filters...]"),
            ("gpx", "open <name>"),
            ("skill", "zip"),
            ("repo", "worktree <name>"),
            ("release", "publish <version>"),
        ]:
            self.assertIn(f"just {name} {example}", expanded)
            self.assertIn("just " + name, overview)
            self.assertIn("just " + name, tree)
            self.assertIn(example, tree)
            self.assertIn(f"just {name} {example}", self.menu(command=name))
        self.assertRegex(tree, r"benchmark\n[ │├─└]+file <file>")
        self.assertNotIn("_companion_preview", tree)
        self.assertNotIn("_companion_build", tree)
        self.assertIn("├", tree)
        self.assertNotIn("\033", tree)
        self.assertIn("\033", self.menu(command="help", color=True))

    def test_completion_scripts(self) -> None:
        """Emit fish and zsh completion scripts without private or internal recipes."""
        for shell in ("fish", "zsh"):
            script = self.menu(shell, command="completions")
            self.assertIn("Run all checks except the WebKit browser tests.", script)
            self.assertNotIn("_companion_preview", script)
            self.assertNotIn("_companion_build", script)
        error = self.menu("unknown", command="completions", status=2)
        self.assertIn("fish", error)
        self.assertIn("zsh", error)

    def assert_root_completions(self, output: str, separator: str) -> str:
        """Check the top-level completions and return the output after the ---."""
        root, rest = output.split("---\n", 1)
        self.assertCountEqual(
            [line.split(separator, 1)[0] for line in root.splitlines()],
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
            ],
        )
        self.assertIn("Build, run and test GPeeks for Mac.", root)
        return rest

    @unittest.skipUnless(shutil.which("fish"), "Fish is not installed")
    def test_fish_completion(self) -> None:
        """Complete commands, recipes and options in fish, inside and outside a project."""
        script = self.menu("fish", command="completions")
        with tempfile.TemporaryDirectory() as other:
            (Path(other) / "Justfile").write_text("elsewhere:\n    @echo elsewhere\n")
            result = subprocess.run(
                ["fish", "--no-config"],
                cwd=self.base,
                env=dict(os.environ, OTHER=other),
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
        self.assertEqual(result.stderr, "")
        self.assertIn(
            "fast\tRun all checks except the WebKit browser tests.", result.stdout
        )
        rest = self.assert_root_completions(result.stdout, "\t")
        values = [line.split("\t")[0] for line in rest.splitlines()]
        self.assertCountEqual(
            values,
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
                "code quality",
                "html",
                "fonts",
                "zsh",
                "elsewhere",
            ],
        )

    @unittest.skipUnless(shutil.which("fish"), "Fish is not installed")
    def test_fish_autoload(self) -> None:
        """Install fish completions that follow each checkout's Justfile and leave other files alone."""
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            other = home / "other checkout"
            other.mkdir()
            shutil.copy(self.base / "Justfile", other)
            shutil.copytree(self.base / "Just", other / "Just")
            mac = other / "Just/Justfile.mac"
            mac.write_text(
                mac.read_text().replace("[Development.run]", "[Development.launch]")
            )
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
                    cwd=self.base,
                    env=env,
                    text=True,
                    capture_output=True,
                    timeout=30,
                    check=False,
                )

            def fresh_shell(commands: str) -> list[str]:
                result = subprocess.run(
                    ["fish", "-c", commands],
                    cwd=self.base,
                    env=env,
                    text=True,
                    capture_output=True,
                    timeout=15,
                    check=True,
                )
                self.assertEqual(result.stderr, "")
                return [line.split("\t")[0] for line in result.stdout.splitlines()]

            result = install("--install")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(install("--install").returncode, 0)
            self.assertCountEqual(
                fresh_shell('complete -C "just "'),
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
                ],
            )
            self.assertEqual(
                fresh_shell('complete -C "just mac ru"'), ["run", "run-language"]
            )
            self.assertEqual(
                fresh_shell(r"""
complete -C 'just companion test br'
complete -C 'just --vers'
complete -C 'just mac run Justf'
complete -C 'just companion format co'
cd "$OTHER/Just"
complete -C 'just mac lau'
string replace '[Development.launch]' '[Development.startup]' < Justfile.mac > edited
mv edited Justfile.mac
complete -C 'just mac sta'
cd ../..
echo 'other-project:' > Justfile
complete -C 'just other-pro'
"""),
                [
                    "browser",
                    "--version",
                    "Justfile",
                    "launch",
                    "startup",
                    "other-project",
                ],
            )
            self.assertEqual(install("--uninstall").returncode, 0)
            target = home / "data/fish/vendor_completions.d/just.fish"
            self.assertFalse(target.exists())
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("# existing completion\n")
            self.assertNotEqual(install("--install").returncode, 0)
            self.assertEqual(target.read_text(), "# existing completion\n")

    @unittest.skipUnless(shutil.which("zsh"), "Zsh is not installed")
    def test_zsh_completion(self) -> None:
        """Complete commands and recipes in zsh and list their descriptions."""
        script = self.menu("zsh", command="completions")
        # A group-writable directory on fpath normally triggers an interactive prompt.
        extra = self.base / "site-functions"
        extra.mkdir()
        extra.chmod(0o775)
        result = subprocess.run(
            ["zsh", "-f"],
            cwd=self.base,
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
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assert_root_completions(result.stdout, ":")
        self.assertIn("live:Run unit and browser tests", result.stdout)
        self.assertIn("sim:Build the standalone simulator", result.stdout)
        self.assertIn("ui automation:", result.stdout)
        self.assertNotIn("publish:", result.stdout)

    def test_other_menus(self) -> None:
        """Forward the arguments of each group's commands to the right recipe."""
        self.assertIn("just release publish", self.menu(command="release"))
        cases = [
            (
                "mac",
                ("run-language", "de", "My ride.gpx"),
                ["_mac_run-language", "de", "My ride.gpx"],
            ),
            ("mac", ("build", "test"), ["_mac_test-app"]),
            ("mac", ("ui", "commands"), ["_mac_ui", "help"]),
            (
                "mac",
                ("screenshots", "window", "map"),
                ["_mac_screenshot-window", "map"],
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
        ]
        for name, args, expected in cases:
            with self.subTest(name=name, args=args):
                self.assertEqual(self.menu(*args, command=name).splitlines(), expected)

    def test_invalid_arguments_never_start_another_recipe(self) -> None:
        """Reject missing or extra arguments with status 2 before any recipe starts."""
        for name, args, reason in [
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
        ]:
            with self.subTest(name=name, args=args):
                self.assertIn(reason, self.menu(*args, command=name, status=2))

    def test_swift_filter_reaches_the_tool_as_one_argument(self) -> None:
        """Pass a filter containing spaces to swift test as a single argument."""
        swift = self.base / "swift"
        swift.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
        swift.chmod(0o755)
        env = dict(os.environ, PATH=f"{self.base}:{os.environ['PATH']}")
        result = subprocess.run(
            ["just", "mac", "test", "--filter", "two words"],
            cwd=self.base,
            env=env,
            capture_output=True,
            text=True,
            check=True,
            timeout=30,
        )
        self.assertEqual(result.stdout.splitlines(), ["test", "--filter", "two words"])

    def test_imported_menu_in_another_project(self) -> None:
        """Show and run a menu imported from another project's Justfile, including nested names."""
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            (base / "Justfile").write_text("import 'Just/Justfile.docs'\n")
            (base / "Just").mkdir()
            (base / "Just/Justfile.docs").write_text(
                """[positional-arguments]
[script("just-more")]
docs *args:
    [Local.build]
    recipe = "render html"
    help = "Build the manual."

    [Local."build pdf"]
    recipe = "render pdf"
    help = "Create a PDF."

    [Local."build print proof"]
    recipe = "render proof"
    help = "Preview the print layout."

    [Local."build printer list"]
    recipe = "render printers"
    help = "List printers."

[private]
render kind:
    @echo {{kind}}
"""
            )
            help_text = self.menu(command="docs", cwd=base)
            self.assertIn("just docs build pdf", help_text)
            self.assertIn("Create a PDF.", help_text)
            branch = self.menu("build", "print", "-h", command="docs", cwd=base)
            self.assertIn("just docs build print proof", branch)
            self.assertNotIn("printer", branch)
            self.assertNotIn("build pdf", branch)
            self.assertEqual(self.menu("build", command="docs", cwd=base), "html\n")
            self.assertEqual(
                self.menu("build", "pdf", command="docs", cwd=base), "pdf\n"
            )


if __name__ == "__main__":
    unittest.main()
