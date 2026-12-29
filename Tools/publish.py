#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.15"
# dependencies = ["rich"]
# ///
"""
Tests, builds and publishes GPeeks on the Mac of the maintainer.

Tools/publish.py release 1.4   makes the release 1.4: the release commit (Tools/release.py cut), every
                               test of the repository on it, GPeeks.dmg built, signed and notarized,
                               then one question, and after a yes main and the tag v1.4 pushed, the
                               release on GitHub and the deploy hooks called. A version that has
                               its tag or its section in the changelog already is refused.
Tools/publish.py preview       the same for main as it is, without a release commit: published as a
                               pre-release named after today, which the website and the update check
                               of the app leave out. A second one on a day replaces the first.
Tools/publish.py dry-run       the tests and the build of the commit that is checked out, and nothing
                               more: GPeeks.dmg is put into this checkout.
Tools/publish.py test          the tests alone, on the files as they are in this checkout, committed
                               or not. A test that fails does not keep the others from running.

Nothing leaves the Mac before the question is answered with yes, and until then the branch main is
as it was. Tests and build run in a checkout of their own, .worktrees/<name> of the main checkout,
which has no ignored file of the working checkout in it. A step that passed is not run again for the
same commit, so the command can be given again after a failure. The whole output of a step is in
.worktrees/<name>.logs. Tests/test_publish.py holds what is expected.
"""

import dataclasses
import datetime as dt
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import time
import urllib.request
from typing import NoReturn

VERSION = re.compile(r"^\d+\.\d+(?:\.\d+)?$")
# What a release needs to be told is in the environment or in this ignored file.
SECRETS = "Sources/GPeeks/.env.local"
# What Tools/notarize.sh asks for.
NOTARY_KEYS = ("APPLE_ID", "APPLE_TEAM_ID", "APPLE_APP_PASSWORD")
# The addresses of deploy hooks of Cloudflare Workers Builds, separated by commas: a POST to one
# builds its Worker anew. The website has to be built after a release to show it.
HOOK_KEY = "CLOUDFLARE_DEPLOY_HOOKS"
COMMANDS = ("git", "gh", "just", "uv", "swift", "node", "npm", "xcrun")
# Of a failed step, this much of the end of its output is shown; the log has the rest.
TAIL = 30


class RefusalError(Exception):
    """What keeps a run from starting or from going on, in words for the maintainer."""


@dataclasses.dataclass(frozen=True)
class Step:
    """One step of a run: what it is called, what it does, and the commands that do it."""

    key: str
    title: str
    about: str
    commands: tuple[tuple[str, ...], ...]
    # Whether the commands get the credentials of the notary service.
    notary: bool = False


@dataclasses.dataclass(frozen=True)
class Run:
    """What a run is of: its kind, the commit it starts from and the tag it ends with."""

    mode: str
    name: str
    base: str
    version: str | None = None
    tag: str | None = None
    # The release commit is made in the copy; false where the tag has it already.
    cut: bool = False
    # A release of that tag is on GitHub and will be replaced: a preview of the same day.
    replaces: bool = False

    @property
    def title(self) -> str:
        """Return the title of the page on GitHub."""
        if self.mode == "preview":
            return f"GPeeks Preview {self.name.removeprefix('preview-')}"
        return f"GPeeks {self.version}"


# The same commands as the workflows in .github/workflows run, in the order of the cheapest failure.
TESTS = (
    Step(
        "packages",
        "Set up: npm packages and WebKit",
        "Installs what the tests of Companion and the website need.",
        (
            ("just", "_companion_install", "_website_install"),
            ("just", "_companion_test", "setup"),
            ("just", "_website_test", "setup"),
        ),
    ),
    Step(
        "tools",
        "Release, skill, schema and menu tests",
        "Tests of the release tools, the skill, the GPX schemas and the just menus.",
        (
            ("just", "_release_test"),
            ("just", "_skill_test"),
            ("just", "_gpx_schema-test"),
            ("just", "_repo_menu-test"),
        ),
    ),
    Step(
        "mac-lint",
        "Mac app: linter",
        "Holds the Swift code to the rules in .swift-format.",
        (("just", "_mac_lint"),),
    ),
    Step(
        "mac-tests",
        "Mac app: tests",
        "Builds the app with its tests and runs Tests/GPeeksTests.",
        (("swift", "build", "--build-tests"), ("swift", "test", "--skip-build")),
    ),
    Step(
        "mac-smoke",
        "Mac app: every fixture in the app",
        "Builds GPeeksTest.app and opens each fixture in it; the app has to answer.",
        (("just", "_mac_smoke"),),
    ),
    Step(
        "companion",
        "Companion",
        "Static checks, build, unit tests and the tests of the app in WebKit.",
        (("just", "_companion_test"),),
    ),
    Step(
        "website",
        "Website",
        "Type check, build, unit and build tests and the tests of the pages in WebKit.",
        (("just", "_website_test"),),
    ),
    Step(
        "parity",
        "Mac app and Companion agree",
        "Both read the fixtures, and their reports are compared.",
        (("just", "_gpx_parity"),),
    ),
)

BUILD = (
    Step(
        "build",
        "Build GPeeks.app",
        "For Apple silicon and Intel, signed with the Developer ID.",
        (("just", "_release_build"),),
    ),
    Step(
        "notarize-app",
        "Notarize GPeeks.app",
        "Apple checks the app; its ticket is stapled to it. Takes minutes.",
        (("just", "_release_notarize", "GPeeks.app"),),
        notary=True,
    ),
    Step(
        "dmg",
        "Pack GPeeks.dmg",
        "The disk image with the app and a link to Applications, signed.",
        (("just", "_release_dmg"),),
    ),
    Step(
        "notarize-dmg",
        "Notarize GPeeks.dmg",
        "Apple checks the disk image; its ticket is stapled to it. Takes minutes.",
        (("just", "_release_notarize", "GPeeks.dmg"),),
        notary=True,
    ),
)

STEPS = TESTS + BUILD


def part(step: Step) -> str:
    """Return the part of a run a step belongs to, as its heading on the screen."""
    return "Tests" if step in TESTS else "Build"


class Quiet:
    """What a run tells whoever watches it. This one tells nothing and answers no."""

    def say(self, text: str = "") -> None:
        """Take a line that is not of a step."""

    # How many steps the run has, for the count beside each.
    total = 0

    def show(self, text: str) -> None:
        """Take text that is shown as it is: the output of a command, the page of a release."""

    def page(self, title: str, text: str) -> None:
        """Take the page of a release, which is Markdown, with its title."""

    def start(self, number: int, step: Step) -> None:
        """Say that a step begins."""

    def output(self, line: str) -> None:
        """Take one line of what a step prints."""

    def finish(self, number: int, step: Step, seconds: float, state: str) -> None:
        """Say how a step ended: passed, failed, or skipped as passed before."""

    def ask(self, question: str) -> bool:  # noqa: ARG002
        """Answer a question with yes or no."""
        return False


def out(arguments: list[str], cwd: pathlib.Path) -> str:
    """Return what a command prints, failing where the command fails."""
    return subprocess.run(
        arguments, cwd=cwd, capture_output=True, text=True, check=True
    ).stdout.strip()


def passes(arguments: list[str], cwd: pathlib.Path) -> bool:
    """Say whether a command ends without an error."""
    return (
        subprocess.run(arguments, cwd=cwd, capture_output=True, check=False).returncode
        == 0
    )


def published(checkout: pathlib.Path, tag: str) -> bool:
    """Say whether GitHub has a release of that tag."""
    return passes(["gh", "release", "view", tag, "--json", "tagName"], checkout)


def unpublish(checkout: pathlib.Path, tag: str) -> None:
    """Delete the release of that tag on GitHub, and the tag there with it."""
    out(["gh", "release", "delete", tag, "--cleanup-tag", "--yes"], checkout)


def home(checkout: pathlib.Path) -> pathlib.Path:
    """Return the main checkout, also when this one is a worktree of it."""
    common = out(
        ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], checkout
    )
    return pathlib.Path(common).parent


def settings(path: pathlib.Path) -> dict[str, str]:
    """Read the KEY=value lines of a file; no file gives none."""
    if not path.is_file():
        return {}
    found = {}
    for line in path.read_text().splitlines():
        key, sign, value = line.partition("=")
        if sign and not key.lstrip().startswith("#"):
            found[key.strip()] = value.strip().strip("\"'")
    return found


def setting(checkout: pathlib.Path, file: str, key: str) -> str:
    """Return a setting from the environment or else from an ignored file of the checkout."""
    return os.environ.get(key) or settings(checkout / file).get(key, "")


def survey(checkout: pathlib.Path, mode: str, version: str | None, today: str) -> Run:
    """
    Look at the checkout and say what the run is of, refusing where it cannot be made.

    A release and a preview are of main, with nothing uncommitted and nothing on GitHub that is
    missing here. A dry run is of whatever commit is checked out.
    """
    if out(["git", "status", "--porcelain"], checkout):
        message = "the tree has changes: commit them first"
        raise RefusalError(message)
    head = out(["git", "rev-parse", "HEAD"], checkout)
    if mode == "dry-run":
        return Run(mode, "dry-run", head)
    if out(["git", "branch", "--show-current"], checkout) != "main":
        message = f"a {mode} is made on main"
        raise RefusalError(message)
    # A push that GitHub refuses at the end would come after everything else was done.
    if not passes(["git", "fetch", "--quiet", "--tags", "origin", "main"], checkout):
        message = "git fetch origin main failed: is GitHub to be reached?"
        raise RefusalError(message)
    if not passes(
        ["git", "merge-base", "--is-ancestor", "origin/main", "HEAD"], checkout
    ):
        message = (
            "main on GitHub has commits that are not here: git pull --rebase first"
        )
        raise RefusalError(message)
    if mode == "preview":
        tag = f"preview-{today}"
        return Run(mode, tag, head, tag=tag, replaces=published(checkout, tag))
    return release_run(checkout, version, head)


def release_run(checkout: pathlib.Path, version: str | None, head: str) -> Run:
    """
    Say what a release of that version is of: a release commit that is yet to be made on main.

    A version that has its tag or its section in the changelog was released, or begun by hand.
    Neither is gone on with: what is published is one commit, made, tested and built by one run.
    """
    if not version or not VERSION.match(version):
        message = f"a version is two or three numbers, as 1.0 or 1.0.1, not {version}"
        raise RefusalError(message)
    tag = f"v{version}"
    if passes(
        ["git", "rev-parse", "--quiet", "--verify", f"refs/tags/{tag}"], checkout
    ):
        message = (
            f"the tag {tag} is there already: a version is released once.\n"
            f"To release {version} anew, delete the tag here and on GitHub and take the version "
            "out of CHANGELOG.md and Info.plist again."
        )
        raise RefusalError(message)
    if f"### [{version}]" in (checkout / "CHANGELOG.md").read_text():
        message = (
            f"CHANGELOG.md has a section [{version}] already: the changes of a release are "
            "under [Unreleased] until this command makes the section."
        )
        raise RefusalError(message)
    return Run(
        "release", f"release-{version}", head, version=version, tag=tag, cut=True
    )


def missing(checkout: pathlib.Path, run: Run) -> list[str]:
    """List what this Mac lacks for the run, each as one line."""
    problems = [
        f"{command} is not installed"
        for command in COMMANDS
        if not shutil.which(command)
    ]
    # The smoke test starts GPeeksTest.app, of which the Mac runs one at a time.
    if passes(["pgrep", "-f", "GPeeksTest.app/Contents/MacOS"], checkout):
        problems.append("GPeeksTest.app is running: just mac ui stop first")
    if problems or run.mode == "test":
        return problems
    identities = subprocess.run(
        ["security", "find-identity", "-v", "-p", "codesigning"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    if "Developer ID Application" not in identities:
        problems.append("the keychain has no certificate Developer ID Application")
    if not passes(["xcrun", "--find", "actool"], checkout):
        problems.append(
            "full Xcode is needed for the app icon, not the command line tools alone"
        )
    problems += [
        f"{key} is not set, in the environment or in {SECRETS}"
        for key in NOTARY_KEYS
        if not setting(checkout, SECRETS, key)
    ]
    if run.tag and not passes(["gh", "auth", "status"], checkout):
        problems.append("gh is not signed in to GitHub: gh auth login")
    return problems


def copy_is_current(folder: pathlib.Path, run: Run, today: str) -> bool:
    """Say whether the checkout of an earlier run can be used again for this one."""
    if not passes(["git", "rev-parse", "HEAD"], folder):
        return False
    if out(["git", "status", "--porcelain", "--untracked-files=no"], folder):
        return False
    if not run.cut:
        return out(["git", "rev-parse", "HEAD"], folder) == run.base
    # A release commit of another day has that day in the changelog.
    changelog = out(["git", "show", "HEAD:CHANGELOG.md"], folder)
    return (
        out(["git", "rev-parse", "HEAD^"], folder) == run.base
        and f"### [{run.version}] - {today}" in changelog
    )


def copy(checkout: pathlib.Path, run: Run, today: str) -> tuple[pathlib.Path, str]:
    """
    Make the checkout the run is tested and built in, and return it with its commit.

    For a release whose tag is yet to be set, the release commit is made here and not on main:
    main gets it only when the release is published.
    """
    folder = home(checkout) / ".worktrees" / run.name
    if folder.exists() and not copy_is_current(folder, run, today):
        subprocess.run(
            ["git", "worktree", "remove", "--force", str(folder)],
            cwd=checkout,
            capture_output=True,
            check=False,
        )
        shutil.rmtree(folder, ignore_errors=True)
    if not folder.exists():
        out(["git", "worktree", "prune"], checkout)
        out(["git", "worktree", "add", "--detach", str(folder), run.base], checkout)
        if run.cut:
            cut = subprocess.run(
                [sys.executable, "-I", "Tools/release.py", "cut", str(run.version)],
                cwd=folder,
                capture_output=True,
                text=True,
                check=False,
            )
            if cut.returncode:
                raise RefusalError(cut.stderr.strip())
            out(
                [
                    "git",
                    "commit",
                    "--quiet",
                    "CHANGELOG.md",
                    "Info.plist",
                    "-m",
                    f"GPeeks {run.version}",
                    "-m",
                    (
                        f"What was under Unreleased in CHANGELOG.md is now the section of {run.version}, "
                        f"and Info.plist has that version. just release publish {run.version} made this "
                        "commit, tested and built it and published it with the tag "
                        f"{run.tag} (Tools/publish.py)."
                    ),
                ],
                folder,
            )
    return folder, out(["git", "rev-parse", "HEAD"], folder)


class Ledger:
    """The steps that passed for one commit, kept beside the checkout they ran in."""

    def __init__(self, folder: pathlib.Path, commit: str) -> None:
        """Read what is written down for the checkout; another commit starts anew."""
        git_dir = out(["git", "rev-parse", "--absolute-git-dir"], folder)
        self.path = pathlib.Path(git_dir) / "publish-steps.json"
        self.commit = commit
        self.passed: list[str] = []
        if self.path.is_file():
            known = json.loads(self.path.read_text())
            if known.get("commit") == commit:
                self.passed = known["passed"]

    def add(self, key: str) -> None:
        """Write down that a step passed."""
        self.passed.append(key)
        self.path.write_text(json.dumps({"commit": self.commit, "passed": self.passed}))


class NoLedger(Ledger):
    """Nothing is written down: every step runs, as for files that are not committed."""

    def __init__(self) -> None:
        """Start with no step passed."""
        self.passed = []

    def add(self, key: str) -> None:
        """Forget that a step passed."""


@dataclasses.dataclass
class Result:
    """How a step ended: passed, failed or skipped, in how many seconds, with its whole output."""

    step: Step
    state: str
    seconds: float
    log: pathlib.Path


def passed(
    step: Step,
    folder: pathlib.Path,
    log: pathlib.Path,
    *,
    notary: dict[str, str],
    display: Quiet,
) -> bool:
    """Run the commands of a step, with their whole output written to the log."""
    environment = {**os.environ, **(notary if step.notary else {})}
    # Line by line, so that the log can be followed while the step runs.
    with log.open("w", buffering=1) as file:
        for command in step.commands:
            file.write(f"$ {' '.join(command)}\n")
            file.flush()
            with subprocess.Popen(
                command,
                cwd=folder,
                env=environment,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                errors="replace",
            ) as process:
                assert process.stdout is not None  # noqa: S101
                try:
                    for line in process.stdout:
                        file.write(line)
                        display.output(line.rstrip())
                except KeyboardInterrupt:
                    process.kill()
                    raise
            if process.returncode:
                return False
    return True


def work(  # noqa: PLR0913
    steps: tuple[Step, ...],
    folder: pathlib.Path,
    ledger: Ledger,
    *,
    logs: pathlib.Path,
    notary: dict[str, str],
    display: Quiet,
    through: bool = False,
) -> list[Result]:
    """
    Run the steps in the checkout, one after the other, and return how each ended.

    The first step that fails ends the run, and the result of that step is the last. With
    `through`, the steps after it run all the same: the tests are independent of each other.
    """
    logs.mkdir(parents=True, exist_ok=True)
    display.total = len(steps)
    results = []
    for number, step in enumerate(steps, start=1):
        log = logs / f"{number:02}-{step.key}.log"
        if step.key in ledger.passed:
            display.finish(number, step, 0, "skipped")
            results.append(Result(step, "skipped", 0, log))
            continue
        display.start(number, step)
        began = time.monotonic()
        state = (
            "passed"
            if passed(step, folder, log, notary=notary, display=display)
            else "failed"
        )
        seconds = time.monotonic() - began
        display.finish(number, step, seconds, state)
        results.append(Result(step, state, seconds, log))
        if state == "passed":
            ledger.add(step.key)
        elif not through:
            break
    return results


def notes(folder: pathlib.Path, run: Run) -> str:
    """Return the text of the page on GitHub, as Tools/release.py of the checkout writes it."""
    arguments = ["preview"] if run.mode == "preview" else ["notes", str(run.version)]
    made = subprocess.run(
        [sys.executable, "-I", "Tools/release.py", *arguments],
        cwd=folder,
        capture_output=True,
        text=True,
        check=False,
    )
    if made.returncode:
        raise RefusalError(made.stderr.strip())
    return made.stdout


def land(checkout: pathlib.Path, run: Run, commit: str) -> None:
    """
    Bring the tested commit and its tag to main on GitHub in one push, then to main here.

    Refuses where main is no longer the commit the tests started from: what would be published is
    then not what was tested. A push that GitHub refuses leaves no tag and main where it was, so
    that the command can be given again.
    """
    tag = str(run.tag)
    if run.cut and (
        out(["git", "rev-parse", "HEAD"], checkout) != run.base
        or out(["git", "status", "--porcelain"], checkout)
    ):
        message = "main has changed since the tests ran: run the command again"
        raise RefusalError(message)
    if run.mode == "preview":
        if run.replaces:
            unpublish(checkout, tag)
        subprocess.run(
            ["git", "tag", "--delete", tag],
            cwd=checkout,
            capture_output=True,
            check=False,
        )
    out(["git", "tag", "--annotate", tag, "--message", run.title, commit], checkout)
    pushed = subprocess.run(
        [
            "git",
            "push",
            "--atomic",
            "origin",
            f"{commit if run.cut else 'main'}:refs/heads/main",
            f"refs/tags/{tag}",
        ],
        cwd=checkout,
        capture_output=True,
        text=True,
        check=False,
    )
    if pushed.returncode:
        out(["git", "tag", "--delete", tag], checkout)
        message = (
            f"GitHub refused the push:\n{pushed.stderr.strip()}\n"
            "Nothing was published and main is as it was. Give the command again to be asked "
            "once more."
        )
        raise RefusalError(message)
    if run.cut:
        out(["git", "merge", "--quiet", "--ff-only", commit], checkout)


def release(
    checkout: pathlib.Path, run: Run, image: pathlib.Path, text: pathlib.Path
) -> str:
    """Make the release on GitHub with the disk image and return its address."""
    arguments = [
        "gh",
        "release",
        "create",
        str(run.tag),
        str(image),
        "--verify-tag",
        "--title",
        run.title,
        "--notes-file",
        str(text),
    ]
    if run.mode == "preview":
        arguments += ["--prerelease", "--latest=false"]
    made = subprocess.run(
        arguments, cwd=checkout, capture_output=True, text=True, check=False
    )
    if made.returncode:
        message = (
            f"gh made no release:\n{made.stderr.strip()}\n"
            f"main and the tag {run.tag} are on GitHub, and GPeeks.dmg is built. Make the release "
            f"with this command:\n{shlex.join(arguments)}"
        )
        raise RefusalError(message)
    return made.stdout.strip()


def deploy_hooks(checkout: pathlib.Path) -> list[str]:
    """Return the addresses of the deploy hooks that are known here, in their order."""
    addresses = setting(checkout, SECRETS, HOOK_KEY).split(",")
    return [
        address.strip()
        for address in addresses
        if address.strip().startswith("https://")
    ]


def call_hooks(addresses: list[str]) -> list[int]:
    """
    Call each deploy hook and return the numbers, from 1, of those that failed.

    A hook that fails does not keep the others from being called. The numbers stand for the
    addresses, which are passwords and are not shown.
    """
    failed = []
    for number, address in enumerate(addresses, start=1):
        request = urllib.request.Request(address, method="POST")  # noqa: S310
        try:
            with urllib.request.urlopen(request, timeout=30):  # noqa: S310
                pass
        except OSError:
            failed.append(number)
    return failed


def tidy(checkout: pathlib.Path, folder: pathlib.Path, logs: pathlib.Path) -> None:
    """Remove the checkout of a run that is over, and its logs."""
    subprocess.run(
        ["git", "worktree", "remove", "--force", str(folder)],
        cwd=checkout,
        capture_output=True,
        check=False,
    )
    shutil.rmtree(logs, ignore_errors=True)


def fail(message: str) -> NoReturn:
    """Print the message to stderr and exit with status 1."""
    print(message, file=sys.stderr)
    sys.exit(1)


def screen() -> Quiet:  # noqa: C901
    """Return the display of a terminal. Rich is imported here: the tests run without it."""
    from rich.console import Console  # noqa: PLC0415
    from rich.markdown import Markdown  # noqa: PLC0415
    from rich.markup import escape  # noqa: PLC0415
    from rich.panel import Panel  # noqa: PLC0415

    console = Console(highlight=False)

    class Screen(Quiet):
        """Each step on a line of its own: what it does, then how it ended and how long it took."""

        status = None
        heading = ""

        def head(self, step: Step) -> None:
            """Print the heading of the part of the run that begins with this step."""
            if part(step) != self.heading:
                self.heading = part(step)
                console.print(f"\n[bold underline]{self.heading}[/]")

        def say(self, text: str = "") -> None:
            """Print a line."""
            console.print(text)

        def show(self, text: str) -> None:
            """Print text as it is; square brackets in it are no markup."""
            console.print(text, markup=False)

        def page(self, title: str, text: str) -> None:
            """Show the page in a box, laid out as GitHub lays it out, under its title."""
            console.print(
                Panel(
                    Markdown(text),
                    title=f"[bold]{escape(title)}[/]",
                    title_align="left",
                    border_style="cyan",
                    padding=(1, 2),
                )
            )

        def start(self, number: int, step: Step) -> None:
            """Show the step with a line that follows its output."""
            self.head(step)
            self.label = f"[bold]{number:>2}/{self.total}  {escape(step.title)}[/]"
            console.print(f"{self.label}\n       [dim]{escape(step.about)}[/]")
            self.status = console.status("       [dim]starting[/]")
            self.status.start()

        def output(self, line: str) -> None:
            """Show the newest line of the output of the step."""
            if self.status and line.strip():
                width = max(20, console.width - 12)
                self.status.update(f"       [dim]{escape(line.strip()[:width])}[/]")

        def finish(self, number: int, step: Step, seconds: float, state: str) -> None:
            """Replace the running line with the result of the step."""
            if self.status:
                self.status.stop()
                self.status = None
            took = f"{int(seconds) // 60}:{int(seconds) % 60:02}"
            if state == "skipped":
                self.head(step)
                console.print(
                    f"[bold]{number:>2}/{self.total}  {escape(step.title)}[/]\n"
                    "       [green]✓[/] [dim]passed in an earlier run on this commit[/]"
                )
            elif state == "passed":
                console.print(f"       [green]✓[/] {took}")
            else:
                console.print(f"       [red]✗ failed[/] after {took}")

        def ask(self, question: str) -> bool:
            """Ask at the terminal; anything but a yes is a no, and so is no terminal."""
            if not sys.stdin.isatty():
                return False
            answer = console.input(f"[bold]{escape(question)}[/] \\[y/N] ")
            return answer.strip().lower() in {"y", "yes", "j", "ja"}

    return Screen()


def outline(display: Quiet, steps: tuple[Step, ...]) -> None:
    """List the steps of a run under the headings of its parts."""
    heading = ""
    for number, step in enumerate(steps, start=1):
        if part(step) != heading:
            heading = part(step)
            display.say(f"  [bold]{heading}[/]")
        display.say(f"  [dim]{number:>2}[/]  {step.title}")


def publishing(run: Run) -> tuple[str, ...]:
    """List what a yes to the question does, in its order."""
    kind = "pre-release" if run.mode == "preview" else "release"
    return (
        *(("Delete the earlier preview of today on GitHub",) if run.replaces else ()),
        (
            f"Move main to the release commit and push it with the tag {run.tag} to GitHub"
            if run.cut
            else f"Push main and the tag {run.tag} to GitHub"
        ),
        f"Publish a {kind} page on GitHub with GPeeks.dmg",
        *(
            ("Call the deploy hooks: Cloudflare builds what they stand for anew",)
            if run.mode == "release"
            else ()
        ),
    )


def announce(display: Quiet, run: Run, commit: str, folder: pathlib.Path) -> None:
    """Say what the run is of and what it will do, before the first step."""
    kinds = {
        "release": f"Release of GPeeks {run.version}",
        "preview": f"Preview of GPeeks, {run.name.removeprefix('preview-')}",
        "dry-run": "Dry run: tests and build, nothing is published",
    }
    display.say(f"\n[bold]{kinds[run.mode]}[/]")
    if not run.cut:
        display.say(f"Commit {commit[:7]}.")
    if run.replaces:
        display.say(f"The preview {run.tag} on GitHub will be replaced.")
    display.say(f"Tested and built in {folder}\n")
    after = (
        (f"Copy GPeeks.dmg to {pathlib.Path(__file__).resolve().parent.parent}",)
        if run.mode == "dry-run"
        else ("Question: Publish Yes or No", *publishing(run))
    )
    display.say("[bold]What happens[/]")
    if run.cut:
        display.say("  [bold]Release commit[/]")
        display.say(
            f"   [green]✓[/]  CHANGELOG.md: what was under Unreleased is the section {run.version}"
        )
        display.say(f"   [green]✓[/]  Info.plist: the version is {run.version}")
        display.say(
            f"   [green]✓[/]  Committed as {commit[:7]} in the copy, not yet on main"
        )
    outline(display, STEPS)
    display.say("  [bold]Then[/]" if run.mode == "dry-run" else "  [bold]Publish[/]")
    for line in after:
        display.say(f"   [dim]→[/]  {line}")
    display.say()


def rebuild(checkout: pathlib.Path, display: Quiet) -> None:
    """Call the deploy hooks after a release and say what came of it."""
    hooks = deploy_hooks(checkout)
    failed = call_hooks(hooks)
    if not hooks:
        display.say(
            f"[yellow]The website was not built anew:[/] no {HOOK_KEY} in the "
            f"environment or in {SECRETS}. Start a build in the Cloudflare dashboard."
        )
    elif failed:
        numbers = ", ".join(str(number) for number in failed)
        display.say(
            f"[yellow]Deploy hook {numbers} of {len(hooks)} failed:[/] start that "
            "build in the Cloudflare dashboard."
        )
    else:
        display.say(f"Cloudflare builds anew: {len(hooks)} deploy hooks called.")


def suggest(display: Quiet) -> None:
    """Say what can follow a run that published nothing."""
    display.say(
        "\n[bold]What can follow[/]\n"
        "  [cyan]open GPeeks.dmg[/]                  try the app that was built\n"
        "  [cyan]just release preview[/]             publish main as a pre-release\n"
        "  [cyan]just release publish <version>[/]   make a release of main\n"
        "Both publish the main branch, whatever was built here."
    )


def after_publishing(checkout: pathlib.Path, run: Run, display: Quiet) -> None:
    """Call the deploy hooks after a release; say how a preview is deleted again."""
    if run.mode == "preview":
        display.say(
            "The website and the update check do not show it.\n\n"
            "To delete it from GitHub again, with its tag:\n"
            f"  [cyan]gh release delete {run.tag} --cleanup-tag[/]"
        )
    else:
        rebuild(checkout, display)


def test(checkout: pathlib.Path, display: Quiet) -> None:
    """
    Run every test of a release on the files of the checkout, and list how each ended.

    Nothing is copied and nothing has to be committed: this is for work that is under way. A step
    that fails does not end the run, so that one run shows everything that is broken.
    """
    problems = missing(checkout, Run("test", "test", ""))
    if problems:
        raise RefusalError("\n".join(problems))
    logs = checkout / ".build" / "test-logs"
    display.say(
        "\n[bold]Every test of the repository, on the files as they are here[/]"
    )
    display.say(f"In {checkout}\n")
    display.say("[bold]What happens[/]")
    outline(display, TESTS)
    display.say()
    results = work(
        TESTS, checkout, NoLedger(), logs=logs, notary={}, display=display, through=True
    )
    display.say("\n[bold]How it ended[/]")
    for number, result in enumerate(results, start=1):
        took = f"{int(result.seconds) // 60}:{int(result.seconds) % 60:02}"
        if result.state == "passed":
            display.say(
                f"  [green]✓[/] [dim]{number:>2}[/]  {result.step.title}  [dim]{took}[/]"
            )
        else:
            display.say(
                f"  [red]✗[/] [dim]{number:>2}[/]  {result.step.title}  [dim]{took}[/]"
            )
            display.say(f"        {result.log}")
    failed = sum(result.state == "failed" for result in results)
    total = int(sum(result.seconds for result in results))
    if failed:
        fail(f"\n{failed} of {len(results)} failed, in {total // 60}:{total % 60:02}.")
    display.say(
        f"\n[green]All {len(results)} passed[/], in {total // 60}:{total % 60:02}."
    )


def main() -> None:
    """Run the command given on the command line, or fail with the usage text."""
    match sys.argv[1:]:
        case ["release", version]:
            mode = "release"
        case ["preview" | "dry-run" | "test" as mode]:
            version = None
        case _:
            fail(str(__doc__).strip())
    checkout = pathlib.Path(__file__).resolve().parent.parent
    today = dt.datetime.now().astimezone().date().isoformat()
    display = screen()
    try:
        if mode == "test":
            test(checkout, display)
        else:
            carry_out(checkout, mode, version, today, display)
    except RefusalError as refusal:
        fail(str(refusal))
    except KeyboardInterrupt:
        fail(
            "\nStopped."
            if mode == "test"
            else "\nStopped. Nothing was published by this run."
        )


def carry_out(
    checkout: pathlib.Path, mode: str, version: str | None, today: str, display: Quiet
) -> None:
    """Make a release, a preview or a dry run: the copy, the tests, the build, the question."""
    run = survey(checkout, mode, version, today)
    problems = missing(checkout, run)
    if problems:
        raise RefusalError("\n".join(problems))
    folder, commit = copy(checkout, run, today)
    logs = folder.parent / f"{run.name}.logs"
    # Before the tests: a changelog or Info.plist that does not fit the version ends the run
    # here and not after the build.
    page = "" if run.mode == "dry-run" else notes(folder, run)
    announce(display, run, commit, folder)
    notary = {key: setting(checkout, SECRETS, key) for key in NOTARY_KEYS}
    last = work(
        STEPS,
        folder,
        Ledger(folder, commit),
        logs=logs,
        notary=notary,
        display=display,
    )[-1]
    if last.state == "failed":
        lines = last.log.read_text().splitlines()[-TAIL:]
        display.show("\n" + "\n".join(lines))
        fail(
            f"\nThe whole output: {last.log}\n"
            "Nothing was published and main is as it was. Give the command again when it is "
            "repaired: steps that passed are not run again for the same commit."
        )
    image = folder / "GPeeks.dmg"
    megabytes = image.stat().st_size / 1_000_000
    if run.mode == "dry-run":
        shutil.copy2(image, checkout / "GPeeks.dmg")
        tidy(checkout, folder, logs)
        display.say(
            f"\n[green]Everything passed.[/] {checkout / 'GPeeks.dmg'} ({megabytes:.0f} MB) "
            "is built, signed and notarized. Nothing was published."
        )
        suggest(display)
        return
    text = logs / "notes.md"
    text.write_text(page)
    display.say(
        f"\n[green]Everything passed.[/] GPeeks.dmg ({megabytes:.0f} MB) is built, signed "
        f"and notarized: build {out(['git', 'rev-list', '--count', 'HEAD'], folder)}, commit {commit[:7]}.\n\nThe page on GitHub:\n"
    )
    display.page(run.title, page)
    display.say("\n[bold]What a yes does[/]")
    for line in publishing(run):
        display.say(f"   [dim]→[/]  {line}")
    display.say()
    if not display.ask(f"Publish {run.title} now?"):
        display.say(
            "\nNot published, and main is as it was. Give the command again to be asked once "
            "more: nothing is tested or built a second time for the same commit."
        )
        return
    land(checkout, run, commit)
    address = release(checkout, run, image, text)
    display.say(f"\n[green]Published:[/] {address}")
    after_publishing(checkout, run, display)
    tidy(checkout, folder, logs)


if __name__ == "__main__":
    main()
