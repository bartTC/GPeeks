# /// script
# requires-python = ">=3.11"
# dependencies = ["rich>=14"]
# ///
"""Give a just recipe grouped help and subcommands.

Copy this file into a project and write the menu as TOML in a Justfile
recipe. The script runs through uv so the project needs no Python package
configuration. Each table pairs a group with a command, in display order.

    [positional-arguments]
    [script("uv", "run", "--quiet", "--script", "Tools/just-menu.py")]
    docs *args:
        [Local.build]
        recipe = "docs-build"
        help = "Build the manual."

        [Local."test browser"]
        recipe = "docs-test browser"
        args = "[filters...]"
        help = "Run browser tests."
"""

from __future__ import annotations

import json
import os
import re
import shlex
import subprocess
import sys
import tomllib
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path
from textwrap import shorten
from typing import TYPE_CHECKING, Self, TypedDict

# Fish reads the installed copy with python3 -IS, without site packages.
if TYPE_CHECKING or sys.argv[1:] != ["--fish-data"]:
    from rich.console import Console
    from rich.rule import Rule
    from rich.text import Text
    from rich.tree import Tree

Completions = dict[str, dict[str, str]]


@dataclass(frozen=True)
class Command:
    """Map a public command to a just recipe and its fixed arguments.

    Angle brackets mark required values, square brackets optional ones.
    An ellipsis lets a variadic recipe consume the rest. A shorthand
    pattern can keep an older single-argument invocation working.
    """

    name: str
    recipe: str
    help: str
    args: str = ""
    flags: list[str] = field(default_factory=list)
    shorthand: str = ""

    @property
    def usage(self) -> str:
        """Show optional literal flags alongside free-form arguments.

        Each flag occupies one optional slot and doubles as a completion.
        """
        return " ".join([*(f"[{flag}]" for flag in self.flags), self.args]).rstrip()

    def label(self) -> Text:
        """Highlight the command and its argument hints in both help views.

        The brackets around optional values are literal text, so Rich
        must leave them intact when applying colours.
        """
        label = Text(self.name, "bold cyan")
        if self.usage:
            label.append(" " + self.usage, "yellow")
        return label

    def add_completions(self, menu: str, index: Completions) -> None:
        """Register each word of a command and its literal argument choices.

        A prefix can be a command itself, as with test and test browser.
        Its description takes precedence over the generic prefix hint.
        Empty entries suppress unrelated recipe suggestions at a leaf.
        """
        prefix = menu
        *parents, word = self.name.split()
        for parent in parents:
            index[prefix].setdefault(parent, f"Show {parent} commands")
            prefix += " " + parent
        index[prefix][word] = shorten(self.help, width=80, placeholder="…")
        prefix += " " + word

        if not self.args:
            index.setdefault(prefix, {})
        for flag in self.flags:
            index[prefix][flag] = f"Option for {self.name}"
            used = f"{prefix} {flag}"
            if not self.args:
                index.setdefault(used, {})
            for other in self.flags:
                if flag != other:
                    index[used][other] = f"Option for {self.name}"
                    if not self.args:
                        index.setdefault(f"{used} {other}", {})
        first = self.args.split(" ", 1)[0].strip("[]<>")
        if "|" in first:
            for choice in first.split("|"):
                index[prefix][choice] = f"Value for {self.name}"
                if len(self.args.split()) == 1:
                    index.setdefault(f"{prefix} {choice}", {})

    def accepts(self, values: tuple[str, ...]) -> bool:
        """Check argument counts before handing control to just.

        Surplus arguments after a fixed-arity recipe can start another
        recipe. Variadic targets validate their own options and filters.
        """
        slots = self.usage.split()
        required = sum(slot.startswith("<") for slot in slots)
        return len(values) >= required and (
            "..." in self.args or len(values) <= len(slots)
        )


@dataclass(frozen=True)
class Group:
    """Collect related commands under a heading in the help output.

    The heading is only used to filter help. Command names must be unique
    across the menu because callers omit the group when running a command.
    """

    name: str
    commands: tuple[Command, ...]


@dataclass(frozen=True)
class Menu:
    """Describe the commands available through one just recipe.

    Both help and dispatch use the same definitions. Changing the order
    of the groups changes the listing without affecting command precedence.
    """

    name: str
    groups: tuple[Group, ...]

    @classmethod
    def parse(cls, name: str, body: str) -> Self:
        """Read a recipe's TOML body from its script or the just dump.

        The filename of the temporary script gives the same recipe name
        as the dump, even for imported files. Invalid TOML or missing
        command fields stop dispatch before a target runs.
        """
        tables = tomllib.loads(body)
        groups = []
        for heading, entries in tables.items():
            commands = tuple(Command(name, **spec) for name, spec in entries.items())
            groups.append(Group(heading, commands))
        return cls(name, tuple(groups))

    def resolve(self, args: tuple[str, ...]) -> list[str] | None:
        """Find the most specific command and prepare its arguments for just.

        A match such as "test browser" takes precedence over "test" even
        when the longer command rejects extra arguments. Only the configured
        recipe needs shell splitting. User arguments already have boundaries.
        """
        match: Command | None = None
        matched_words = 0
        for group in self.groups:
            for command in group.commands:
                words = tuple(command.name.split())
                if len(words) > matched_words and args[: len(words)] == words:
                    match = command
                    matched_words = len(words)
                elif (
                    match is None
                    and command.shorthand
                    and len(args) == 1
                    and re.fullmatch(command.shorthand, args[0])
                ):
                    match = command

        if match is None:
            return None
        rest = args[matched_words:]
        if not match.accepts(rest):
            return None
        return [*shlex.split(match.recipe), *rest]


@dataclass(frozen=True)
class HelpRow:
    """Keep the styled command label and its description together.

    Rich measures the finished labels in terminal cells so all groups
    share one description column even with wide characters and colour.
    """

    label: Text
    description: Text

    @classmethod
    def from_command(cls, command: Command, prefix: str, grey: str) -> Self:
        """Highlight the parts of a command that vary between rows.

        Labels and descriptions are literal text so brackets in argument
        hints or help examples never become Rich markup.
        """
        label = Text.assemble((f"  {prefix} ", grey), command.label())
        return cls(label, Text(command.help.strip(), grey))

    def render(self, console: Console, indent: int, width: int, stacked: bool) -> None:
        """Print the description alongside the label or below it on narrow screens.

        Wrapped lines align with the first line of help. Blank lines between
        paragraphs stay empty so copying the text preserves the breaks.
        """
        if stacked:
            console.print(self.label)
        for index, line in enumerate(self.description.wrap(console, width)):
            line.rstrip()
            start = Text() if stacked or index else self.label.copy()
            if line:
                start.pad_right(indent - start.cell_len)
            console.print(start + line)


def menu_branch(menu: Menu) -> Tree:
    """Group one menu's command labels under its invocation.

    Only the argument hints appear at the leaves. Running the menu
    directly shows the longer descriptions.
    """
    branch = Tree(Text(f"just {menu.name}", "bold cyan"))
    for section in menu.groups:
        heading = branch.add(Text(section.name, "magenta"))
        for command in section.commands:
            heading.add(command.label())
    return branch


class Recipe(TypedDict):
    """Describe the parts of a just dump used for menu discovery.

    Literal script lines are lists of text fragments. Expressions are
    unsuitable for completion because they would require evaluation.
    """

    body: list[list[str]]
    attributes: list[str | dict[str, object]]


def read_menu(name: str, recipes: dict[str, Recipe]) -> Menu:
    """Parse an imported menu without executing its recipe.

    The tree and both shells use the literal TOML from the same dump.
    """
    lines = recipes[name]["body"]
    return Menu.parse(name, "\n".join("".join(line) for line in lines))


def dump_recipes() -> dict[str, Recipe]:
    """Collect all imported recipes in one pass.

    Only entries referenced by the overview are shown in the menu tree.
    """
    dump = subprocess.check_output(["just", "--dump", "--dump-format", "json"])
    recipes: dict[str, Recipe] = json.loads(dump)["recipes"]
    return recipes


def show_tree(root: Menu) -> None:
    """Show every menu and its command arguments.

    The overview determines the display order, independent of the order
    in which just resolves imports.
    """
    recipes = dump_recipes()
    tree = Tree(Text("just", "bold"), guide_style="grey42")
    for group in root.groups:
        category = tree.add(Text(group.name, "bold magenta"))
        for entry in group.commands:
            category.children.append(menu_branch(read_menu(entry.recipe, recipes)))
    Console(color_system=None if "NO_COLOR" in os.environ else "auto").print(tree)


def suggestions(root: Menu, recipes: dict[str, Recipe]) -> Completions:
    """Group suggestions by the words already typed.

    The empty prefix keeps files and variable assignments out of the
    top-level menu. Help accepts a whole group name as one argument.
    Free-form arguments stay with the native shell completer.
    """
    index: Completions = defaultdict(dict)
    index[""] = {
        command.name: shorten(command.help, width=80, placeholder="…")
        for group in root.groups
        for command in group.commands
    }
    index[""]["help"] = "Show the complete command tree with arguments."
    if "completions" in recipes:
        index[""]["completions"] = "Print or install shell completions."
        index["completions"] = {
            "fish": "Fish completion script",
            "zsh": "Zsh completion script",
        }
    for entry in (cmd for section in root.groups for cmd in section.commands):
        menu = read_menu(entry.recipe, recipes)
        index[menu.name]["help"] = "Show help for a group"
        for group in menu.groups:
            index[f"{menu.name} help"][group.name.lower()] = f"Show {group.name}"
            for command in group.commands:
                command.add_completions(menu.name, index)
    return index


FISH = r"""function __just_menu
    set -l words (commandline -opc)
    set -l dir "$PWD"
    while test "$dir" != /; and not test -f "$dir/Justfile"; and not test -f "$dir/justfile"; and not test -f "$dir/.justfile"
        set dir (path dirname "$dir")
    end
    if test "$dir" -ef @ROOT@; and not string match -q -- '-*' (commandline -ct)
        set -l prefix (string join ' ' -- $words[2..-1])
        switch "$prefix"
@CASES@
        end
    end
    JUST_COMPLETE=fish just -- $words (commandline -ct)
end
complete -e -c just
complete -k -x -c just -a '(__just_menu)'"""


ZSH = r"""if ! (( $+functions[compdef] )); then
    print -u2 'Run autoload -Uz compinit && compinit before loading just completions.'
    return 1
fi
source <(JUST_COMPLETE=zsh just)
typeset -g _just_menu_native=${_comps[just]}
_just_menu() {
    local dir=$PWD
    local -a candidates
    while [[ $dir != / && ! -f $dir/Justfile && ! -f $dir/justfile && ! -f $dir/.justfile ]]; do
        dir=$dir:h
    done
    if [[ $dir -ef @ROOT@ && $words[CURRENT] != -* ]]; then
        case "${(j: :)words[2,CURRENT-1]}" in
@CASES@
        esac
    fi
    if (( $#candidates )); then
        _describe 'just commands' candidates
    else
        "$_just_menu_native" "$@"
    fi
}
compdef _just_menu just"""


def fish_quote(value: str) -> str:
    """Quote one literal for Fish, including apostrophes in help text.

    Fish allows both a backslash and a quote to be escaped inside
    single quotes. POSIX shell quoting handles backslashes differently.
    """
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


FISH_AUTOLOAD = r"""function __just_menu
    set -l words (commandline -opc)
    if not string match -q -- '-*' (commandline -ct)
        set -l dump (command just --no-dotenv --dump --dump-format json 2>/dev/null | string collect)
        if test -n "$dump"
            if not set -q __just_menu_dump; or test "$dump" != "$__just_menu_dump"
                set -g __just_menu_dump "$dump"
                set -g __just_menu_rows (printf '%s\n' "$dump" | command @READ_MENU@ 2>/dev/null)
            end
            set -l prefix (string join ' ' -- $words[2..-1])
            set -l key (string escape --style=regex -- "$prefix")
            printf '%s\n' $__just_menu_rows | string replace -rf "^$key"'\t' ''
            and return
        end
    end
    JUST_COMPLETE=fish command just -- $words (commandline -ct)
end
complete -k -x -c just -a '(__just_menu)'"""


def fish_data() -> None:
    """Read a just dump as data and emit tab-separated suggestions.

    A directory can contain arbitrary code. Never run its recipes, import
    its helper or source its output. Non-menu projects get native completion.
    """
    dump = json.load(sys.stdin)
    recipes = dump["recipes"]
    default = recipes.get("default")
    if not default or not any(
        "script" in attr for attr in default["attributes"] if isinstance(attr, dict)
    ):
        return
    root = read_menu("default", recipes)
    index = suggestions(root, recipes)
    for prefix, choices in index.items():
        if not choices:
            print(prefix, "", sep="\t")
        for word, description in choices.items():
            print(prefix, word, description, sep="\t")


def install_fish(*, remove: bool) -> int:
    """Manage Fish's per-user completion and its isolated menu reader.

    The reader is a local copy so deleting the source worktree is safe.
    Refuse to replace an unrelated file or follow a destination symlink.
    """
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    target = data / "fish/vendor_completions.d/just.fish"
    reader = data / "just-menu/just-menu.py"
    marker = "# Managed by just-menu.py for Fish completion.\n"
    # Resolve uv's interpreter symlink before the script environment expires.
    python = fish_quote(str(Path(sys.executable).resolve()))
    read_menu_command = f"{python} -IS {fish_quote(str(reader))} --fish-data"
    files = {
        reader: Path(__file__).read_text(encoding="utf-8"),
        target: FISH_AUTOLOAD.replace("@READ_MENU@", read_menu_command) + "\n",
    }
    for path in files:
        if path.is_symlink() or (
            path.exists()
            and (
                not path.is_file() or not path.read_bytes().startswith(marker.encode())
            )
        ):
            print(f"Leaving existing file untouched: {path}", file=sys.stderr)
            return 1
    for path, body in files.items():
        if remove:
            path.unlink(missing_ok=True)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(marker + body, encoding="utf-8")
    print(f"{'Removed' if remove else 'Installed'} {target}")
    print("Open a new Fish session to apply the change.")
    return 0


def completion_script(root: Menu, shell: str) -> str:
    """Build a checkout-specific shell function with the suggestions in memory.

    Sourcing the script refreshes the snapshot. Tab never imports Python
    or runs a recipe from a directory the user has just entered.
    """
    cases = []
    for prefix, choices in suggestions(root, dump_recipes()).items():
        if not choices:
            if shell == "fish":
                cases.append(
                    f"            case {fish_quote(prefix)}\n                return 0"
                )
            else:
                cases.append(f"            {shlex.quote(prefix)}) return 0 ;;")
        elif shell == "fish":
            rows = " ".join(
                fish_quote(f"{word}\t{help_text}")
                for word, help_text in choices.items()
            )
            cases.append(
                f"            case {fish_quote(prefix)}\n                printf '%s\\n' {rows}\n                return"
            )
        else:
            rows = " ".join(
                shlex.quote(f"{word}:{help_text}")
                for word, help_text in choices.items()
            )
            cases.append(f"            {shlex.quote(prefix)}) candidates=({rows}) ;;")
    template, quote = (FISH, fish_quote) if shell == "fish" else (ZSH, shlex.quote)
    return template.replace("@CASES@", "\n".join(cases)).replace(
        "@ROOT@", quote(str(Path.cwd())), 1
    )


def show_help(menu: Menu, error: str | None = None) -> None:
    """Print the selected groups, sending usage errors and their help to stderr.

    Descriptions wrap at 80 columns. If fewer than 40 columns would remain
    beside the longest label, each label gets a line of its own.
    """
    console = Console(
        stderr=error is not None,
        color_system=None if "NO_COLOR" in os.environ else "auto",
        highlight=False,
        markup=False,
    )
    grey = "bright_black" if console.color_system == "standard" else "grey66"
    root = menu.name == "default"
    prefix = "just" if root else f"just {menu.name}"

    if error:
        console.print(Text(error, "bold red"))
        console.print()
    console.print(Text.assemble((prefix, "bold"), (" <command> [arguments]", "cyan")))
    if root:
        console.print(
            Text.assemble(
                ("just ", grey),
                ("help", "bold cyan"),
                ("                    Full command tree", grey),
            )
        )
        console.print(
            Text.assemble(
                ("just ", grey),
                ("completions", "bold cyan"),
                (" <fish|zsh>", "yellow"),
                ("  Tab completion. Add --install for Fish.", grey),
            )
        )
    elif len(menu.groups) > 1:
        console.print(
            Text.assemble(
                (prefix, grey), (" help", "bold cyan"), (" <group>", "yellow")
            )
        )

    rows = {
        group.name: [HelpRow.from_command(cmd, prefix, grey) for cmd in group.commands]
        for group in menu.groups
    }
    column = max(row.label.cell_len for group in rows.values() for row in group) + 3
    stacked = console.width - column < 40
    indent = 4 if stacked else column
    width = max(1, min(80, console.width - indent))

    for heading, commands in rows.items():
        console.print()
        console.print(
            Rule(Text(heading, "bold magenta"), style="grey42", align="left"),
            width=indent + width,
        )
        for row in commands:
            row.render(console, indent, width, stacked)


def main(path: str, *args: str) -> int:
    """Show help or replace the menu process with the requested recipe.

    Empty input and explicit help succeed without starting a target.
    Unknown groups or commands produce usage status 2. A launched recipe
    controls its own exit status and receives terminal signals directly.
    """
    script = Path(path)
    menu = Menu.parse(script.name, script.read_text(encoding="utf-8"))
    if menu.name == "default" and args[:1] == ("--completions",):
        if args[1:] in (("fish", "--install"), ("fish", "--uninstall")):
            return install_fish(remove=args[-1] == "--uninstall")
        if len(args) != 2 or args[1] not in ("fish", "zsh"):
            print(
                "Usage: just completions fish [--install|--uninstall] or just completions zsh",
                file=sys.stderr,
            )
            return 2
        print(completion_script(menu, args[1]))
        return 0
    if menu.name == "default" and args == ("--tree",):
        show_tree(menu)
        return 0
    if not args or args == ("help",) or "-h" in args or "--help" in args:
        show_help(menu)
        return 0

    if args[0] == "help":
        name = " ".join(args[1:])
        for group in menu.groups:
            if group.name.casefold() == name.casefold():
                show_help(Menu(menu.name, (group,)))
                return 0
        show_help(menu, f'Unknown group "{name}".')
        return 2

    target = menu.resolve(args)
    if target is None:
        show_help(menu, "Unknown command or arguments: " + " ".join(args))
        return 2
    os.execvp("just", ["just", "--", *target])


if __name__ == "__main__":
    if sys.argv[1:] == ["--fish-data"]:
        fish_data()
    else:
        sys.exit(main(*sys.argv[1:]))
