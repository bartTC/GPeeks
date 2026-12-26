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

import json
import os
import re
import shlex
import subprocess
import sys
import tomllib
from dataclasses import dataclass
from pathlib import Path
from typing import Self

from rich.console import Console
from rich.rule import Rule
from rich.text import Text
from rich.tree import Tree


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
    shorthand: str = ""

    def label(self) -> Text:
        """Highlight the command and its argument hints in both help views.

        The brackets around optional values are literal text, so Rich
        must leave them intact when applying colours.
        """
        label = Text(self.name, "bold cyan")
        if self.args:
            label.append(" " + self.args, "yellow")
        return label

    def accepts(self, values: tuple[str, ...]) -> bool:
        """Check argument counts before handing control to just.

        Surplus arguments after a fixed-arity recipe can start another
        recipe. Variadic targets validate their own options and filters.
        """
        slots = self.args.split()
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


def show_tree(root: Menu) -> None:
    """Show every menu and its command arguments without executing any recipes.

    One JSON dump gives the literal TOML bodies of all imported menus.
    Only menus named by the root participate, so private targets and
    checkout-specific recipes stay out of the public tree.
    """
    dump = subprocess.check_output(["just", "--dump", "--dump-format", "json"])
    recipes = json.loads(dump)["recipes"]
    tree = Tree(Text("just", "bold"), guide_style="grey42")
    for group in root.groups:
        category = tree.add(Text(group.name, "bold magenta"))
        for entry in group.commands:
            lines = recipes[entry.recipe]["body"]
            menu = Menu.parse(entry.recipe, "\n".join("".join(line) for line in lines))
            category.children.append(menu_branch(menu))
    Console(color_system=None if "NO_COLOR" in os.environ else "auto").print(tree)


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
                ("just ", grey), ("help", "bold cyan"), ("  Full command tree", grey)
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
    sys.exit(main(*sys.argv[1:]))
