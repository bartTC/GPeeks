"""Run just release test: what Tools/publish.py does with a checkout, short of GitHub and Apple."""

import importlib.util
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]

spec = importlib.util.spec_from_file_location("publish", ROOT / "Tools/publish.py")
publish = importlib.util.module_from_spec(spec)
sys.modules["publish"] = publish
spec.loader.exec_module(publish)

TODAY = "2026-12-29"

PLIST = """<plist version="1.0">
<dict>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>GPeeksReaderLevel</key><integer>2</integer>
    <key>GPeeksWriterLevel</key><integer>3</integer>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
"""

# 1.0 is out and one fix waits under Unreleased, with its summary.
CHANGELOG = """# Changelog

## Mac

### [Unreleased]

Tracks open in every case.

- [2026-12-22] Fixed opening a track without heights.

### [1.0] - 2026-12-21

The first release.

- The route on a map.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.0...HEAD
"""


def git(folder: Path, *arguments: str) -> str:
    """Run git in a folder and return what it prints."""
    return subprocess.run(
        ["git", *arguments], cwd=folder, capture_output=True, text=True, check=True
    ).stdout.strip()


class Recorder(publish.Quiet):
    """A display that writes down how each step ended."""

    def __init__(self) -> None:
        """Start with nothing written down."""
        self.ended: list[tuple[str, str]] = []

    def finish(
        self, _number: int, step: publish.Step, _seconds: float, state: str
    ) -> None:
        """Write down the step and how it ended."""
        self.ended.append((step.key, state))


@pytest.fixture
def github() -> set[str]:
    """Return the tags GitHub has a release of."""
    return {"v1.0"}


@pytest.fixture
def origin(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """Make the repository that stands in for the one on GitHub."""
    base = tmp_path.resolve()
    # The settings of whoever runs the tests (signing, hooks, a default branch) stay out.
    settings = base / "gitconfig"
    settings.write_text("[user]\n\tname = Test\n\temail = test@example.com\n")
    monkeypatch.setenv("GIT_CONFIG_GLOBAL", str(settings))
    monkeypatch.setenv("GIT_CONFIG_NOSYSTEM", "1")
    origin = base / "origin.git"
    git(base, "init", "--quiet", "--bare", "--initial-branch=main", str(origin))
    return origin


@pytest.fixture
def checkout(origin: Path, github: set[str], monkeypatch: pytest.MonkeyPatch) -> Path:
    """Make a checkout of main with 1.0 released and tagged, and pushed to the origin."""
    checkout = origin.parent / "checkout"
    git(origin.parent, "clone", "--quiet", str(origin), str(checkout))
    git(checkout, "checkout", "--quiet", "-b", "main")
    (checkout / "Tools").mkdir()
    shutil.copy(ROOT / "Tools/release.py", checkout / "Tools/release.py")
    (checkout / "CHANGELOG.md").write_text(CHANGELOG)
    (checkout / "Info.plist").write_text(PLIST)
    (checkout / ".gitignore").write_text(".worktrees/\n")
    git(checkout, "add", ".")
    git(checkout, "commit", "--quiet", "-m", "GPeeks 1.0")
    git(checkout, "tag", "--annotate", "v1.0", "--message", "GPeeks 1.0")
    git(checkout, "push", "--quiet", "origin", "main", "v1.0")

    def unpublish(checkout: Path, tag: str) -> None:
        """Do what gh release delete --cleanup-tag does: the release and its tag on GitHub go."""
        github.discard(tag)
        git(checkout, "push", "--quiet", "origin", f":refs/tags/{tag}")

    monkeypatch.setattr(publish, "published", lambda _checkout, tag: tag in github)
    monkeypatch.setattr(publish, "unpublish", unpublish)
    return checkout


def add_commit(checkout: Path, name: str = "later.txt") -> str:
    """Add a commit to main of the checkout and return it."""
    (checkout / name).write_text("later\n")
    git(checkout, "add", name)
    git(checkout, "commit", "--quiet", "-m", f"Add {name}")
    return git(checkout, "rev-parse", "HEAD")


def head(folder: Path) -> str:
    """Return the commit a folder has checked out."""
    return git(folder, "rev-parse", "HEAD")


def on_github(origin: Path, name: str) -> str:
    """Return the commit a branch or tag of the origin points to, or nothing where it has none."""
    found = subprocess.run(
        ["git", "rev-parse", "--quiet", "--verify", name + "^{commit}"],
        cwd=origin,
        capture_output=True,
        text=True,
        check=False,
    )
    return found.stdout.strip()


def refused(checkout: Path, mode: str, version: str | None = None) -> str:
    """Return the reason a run of that kind is refused."""
    with pytest.raises(publish.RefusalError) as refusal:
        publish.survey(checkout, mode, version, TODAY)
    return str(refusal.value)


# What a run is of


def test_a_new_release_starts_from_main_and_makes_its_commit(checkout: Path) -> None:
    """Take main as the base of a version that has no tag, with a release commit to make."""
    run = publish.survey(checkout, "release", "1.1", TODAY)
    assert run.base == head(checkout)
    assert (run.tag, run.cut, run.title) == ("v1.1", True, "GPeeks 1.1")


def test_a_version_that_has_its_tag_is_refused_also_without_a_release(
    checkout: Path,
) -> None:
    """Refuse a version whose tag is set, whether or not GitHub has a release of it."""
    add_commit(checkout, "release.txt")
    git(checkout, "tag", "--annotate", "v1.1", "--message", "GPeeks 1.1")
    git(checkout, "push", "--quiet", "origin", "main", "v1.1")
    assert "v1.1" in refused(checkout, "release", "1.1")


def test_a_version_that_is_in_the_changelog_is_refused(checkout: Path) -> None:
    """Refuse a version that has its section in the changelog and no tag."""
    subprocess.run(
        [sys.executable, "-I", "Tools/release.py", "cut", "1.1"],
        cwd=checkout,
        check=True,
    )
    git(checkout, "commit", "--quiet", "-am", "GPeeks 1.1")
    git(checkout, "push", "--quiet", "origin", "main")
    assert "[1.1]" in refused(checkout, "release", "1.1")


def test_nothing_is_released_twice(checkout: Path) -> None:
    """Refuse a version that is released."""
    assert "v1.0" in refused(checkout, "release", "1.0")


def test_a_release_needs_main_with_nothing_uncommitted_and_all_of_github(
    checkout: Path, origin: Path, subtests: pytest.Subtests
) -> None:
    """Refuse a release with changes in the tree, off main, behind GitHub or with a bad version."""
    assert "two or three numbers" in refused(checkout, "release", "v1.1")
    other = checkout.parent / "other"
    git(checkout.parent, "clone", "--quiet", str(origin), str(other))
    (other / "theirs.txt").write_text("theirs\n")
    git(other, "add", ".")
    git(other, "commit", "--quiet", "-m", "Theirs")
    git(other, "push", "--quiet", "origin", "main")
    assert "commits that are not here" in refused(checkout, "release", "1.1")
    git(checkout, "pull", "--quiet", "--rebase", "origin", "main")
    git(checkout, "checkout", "--quiet", "-b", "side")
    assert "made on main" in refused(checkout, "release", "1.1")
    assert "made on main" in refused(checkout, "preview")
    (checkout / "Info.plist").write_text(PLIST + "\n")
    for mode in ("release", "preview", "dry-run"):
        with subtests.test(mode=mode):
            assert "tree has changes" in refused(checkout, mode, "1.1")


def test_a_dry_run_is_of_whatever_is_checked_out(checkout: Path) -> None:
    """Take the commit of another branch for a dry run, with no tag to set."""
    git(checkout, "checkout", "--quiet", "-b", "side")
    commit = add_commit(checkout)
    run = publish.survey(checkout, "dry-run", None, TODAY)
    assert (run.base, run.tag, run.cut) == (commit, None, False)


def test_a_preview_is_named_after_the_day_and_replaces_that_days(
    checkout: Path, github: set[str]
) -> None:
    """Name the tag of a preview after today and say whether GitHub has one of today."""
    run = publish.survey(checkout, "preview", None, TODAY)
    assert (run.tag, run.cut, run.replaces) == ("preview-2026-12-29", False, False)
    assert run.title == "GPeeks Preview 2026-12-29"
    github.add("preview-2026-12-29")
    assert publish.survey(checkout, "preview", None, TODAY).replaces


# The checkout a run is tested and built in


def cut_day() -> str:
    """Return the day Tools/release.py writes into the changelog today."""
    return publish.dt.datetime.now().astimezone().date().isoformat()


def test_the_release_commit_is_made_beside_main_and_main_stays(checkout: Path) -> None:
    """Make the release commit in the copy: main, its tree and its tags are as before."""
    before = head(checkout)
    run = publish.survey(checkout, "release", "1.1", TODAY)
    folder, commit = publish.copy(checkout, run, cut_day())
    assert folder == checkout / ".worktrees/release-1.1"
    assert git(folder, "rev-parse", "HEAD^") == before
    assert head(folder) == commit
    assert "### [1.1] - " in (folder / "CHANGELOG.md").read_text()
    assert "<string>1.1</string>" in (folder / "Info.plist").read_text()
    assert head(checkout) == before
    assert git(checkout, "status", "--porcelain") == ""
    assert (checkout / "CHANGELOG.md").read_text() == CHANGELOG
    assert git(checkout, "tag", "--list") == "v1.0"


def test_the_copy_is_kept_for_the_same_commit_and_made_anew_for_another(
    checkout: Path,
) -> None:
    """Use the checkout of an earlier run again until main, or the day, is another."""
    run = publish.survey(checkout, "release", "1.1", TODAY)
    folder, commit = publish.copy(checkout, run, cut_day())
    (folder / "built").write_text("what a build left\n")
    assert publish.copy(checkout, run, cut_day()) == (folder, commit)
    assert (folder / "built").exists()
    # The changelog of the copy names the day it was cut, which is no longer today.
    publish.copy(checkout, run, "2099-01-01")
    assert not (folder / "built").exists()
    (folder / "built").write_text("what a build left\n")
    later = add_commit(checkout)
    git(checkout, "push", "--quiet", "origin", "main")
    run = publish.survey(checkout, "release", "1.1", TODAY)
    folder, commit = publish.copy(checkout, run, cut_day())
    assert not (folder / "built").exists()
    assert git(folder, "rev-parse", "HEAD^") == later


def test_a_release_without_a_summary_is_refused_and_main_stays(checkout: Path) -> None:
    """Refuse where Tools/release.py refuses the changelog, with its reason."""
    (checkout / "CHANGELOG.md").write_text(
        CHANGELOG.replace("Tracks open in every case.\n\n", "")
    )
    git(checkout, "commit", "--quiet", "-am", "No summary")
    git(checkout, "push", "--quiet", "origin", "main")
    before = head(checkout)
    run = publish.survey(checkout, "release", "1.1", TODAY)
    with pytest.raises(publish.RefusalError) as refusal:
        publish.copy(checkout, run, cut_day())
    assert "no summary above its list" in str(refusal.value)
    assert head(checkout) == before


def test_a_dry_run_is_copied_as_it_is(checkout: Path) -> None:
    """Check out the commit itself for a dry run, with no commit added."""
    run = publish.survey(checkout, "dry-run", None, TODAY)
    folder, commit = publish.copy(checkout, run, TODAY)
    assert (head(folder), commit) == (head(checkout), head(checkout))


# The steps


def shell_steps(*commands: str) -> tuple[publish.Step, ...]:
    """Return one step for each shell command, named a, b, c and so on."""
    return tuple(
        publish.Step("abcdef"[index], f"Step {index}", "", (("sh", "-c", command),))
        for index, command in enumerate(commands)
    )


def work(checkout: Path, steps: tuple[publish.Step, ...], commit: str = "one") -> tuple:
    """Run the steps in the checkout and return the failed log and how each step ended."""
    recorder = Recorder()
    last = publish.work(
        steps,
        checkout,
        publish.Ledger(checkout, commit),
        logs=checkout.parent / "logs",
        notary={"APPLE_ID": "somebody"},
        display=recorder,
    )[-1]
    return last.log if last.state == "failed" else None, recorder.ended


def test_the_first_failed_step_ends_the_run_and_its_output_is_kept(
    checkout: Path,
) -> None:
    """Stop at the step that fails, run none after it, and keep what it printed."""
    failed, ended = work(
        checkout, shell_steps("echo first", "echo broken; exit 3", "touch ../third")
    )
    assert ended == [("a", "passed"), ("b", "failed")]
    assert not (checkout.parent / "third").exists()
    assert "broken" in failed.read_text()


def test_the_tests_alone_all_run_also_after_one_that_fails(checkout: Path) -> None:
    """Run every step of a run of the tests, write nothing down, and say how each ended."""
    steps = shell_steps("echo first", "echo broken; exit 3", "echo third")
    for _ in range(2):
        results = publish.work(
            steps,
            checkout,
            publish.NoLedger(),
            logs=checkout.parent / "logs",
            notary={},
            display=Recorder(),
            through=True,
        )
        assert [(result.step.key, result.state) for result in results] == [
            ("a", "passed"),
            ("b", "failed"),
            ("c", "passed"),
        ]
    assert "broken" in results[1].log.read_text()


def test_a_step_with_several_commands_stops_at_the_one_that_fails(
    checkout: Path,
) -> None:
    """Run the commands of a step in order and none after one that fails."""
    step = publish.Step(
        "a", "Step", "", (("sh", "-c", "exit 1"), ("sh", "-c", "touch ../second"))
    )
    failed, _ = work(checkout, (step,))
    assert failed is not None
    assert not (checkout.parent / "second").exists()


def test_what_passed_is_not_run_again_for_the_same_commit(checkout: Path) -> None:
    """Skip the steps that passed when the run is repeated, and run them for another commit."""
    count = checkout.parent / "count"
    gate = checkout.parent / "gate"
    steps = shell_steps(f"echo run >> {count}", f"test -f {gate}")
    assert work(checkout, steps)[0] is not None
    gate.write_text("")
    failed, ended = work(checkout, steps)
    assert failed is None
    assert ended == [("a", "skipped"), ("b", "passed")]
    assert count.read_text() == "run\n"
    _, ended = work(checkout, steps, commit="two")
    assert ended == [("a", "passed"), ("b", "passed")]
    assert count.read_text() == "run\nrun\n"


def test_only_the_notary_steps_get_the_credentials(
    checkout: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Hand the credentials of the notary service to the steps that are marked for them."""
    seen = checkout.parent / "seen"
    command = ("sh", "-c", f"(printenv APPLE_ID || echo none) >> {seen}")
    monkeypatch.delenv("APPLE_ID", raising=False)
    work(
        checkout,
        (
            publish.Step("a", "Test", "", (command,)),
            publish.Step("b", "Notarize", "", (command,), notary=True),
        ),
    )
    assert seen.read_text() == "none\nsomebody\n"


def test_the_tests_come_before_the_build() -> None:
    """Build and notarize only after every test, and each step once."""
    keys = [step.key for step in publish.STEPS]
    assert len(keys) == len(set(keys))
    assert keys.index("parity") < keys.index("build")
    assert keys[-4:] == ["build", "notarize-app", "dmg", "notarize-dmg"]
    assert [step.key for step in publish.STEPS if step.notary] == [
        "notarize-app",
        "notarize-dmg",
    ]


# Publishing


def test_a_release_brings_its_commit_and_tag_to_main_here_and_on_github(
    checkout: Path, origin: Path
) -> None:
    """Move main to the tested commit, tag it and push both."""
    run = publish.survey(checkout, "release", "1.1", TODAY)
    _, commit = publish.copy(checkout, run, cut_day())
    publish.land(checkout, run, commit)
    assert head(checkout) == commit
    assert git(checkout, "branch", "--show-current") == "main"
    assert git(checkout, "rev-parse", "v1.1^{commit}") == commit
    assert on_github(origin, "main") == commit
    assert on_github(origin, "v1.1") == commit


def test_nothing_is_published_when_main_changed_after_the_tests(
    checkout: Path, origin: Path
) -> None:
    """Refuse to publish where main is no longer the commit that was tested from."""
    run = publish.survey(checkout, "release", "1.1", TODAY)
    _, commit = publish.copy(checkout, run, cut_day())
    before = on_github(origin, "main")
    later = add_commit(checkout)
    with pytest.raises(publish.RefusalError) as refusal:
        publish.land(checkout, run, commit)
    assert "main has changed" in str(refusal.value)
    assert head(checkout) == later
    assert git(checkout, "tag", "--list") == "v1.0"
    assert (on_github(origin, "main"), on_github(origin, "v1.1")) == (before, "")


def test_a_push_that_github_refuses_leaves_no_tag_and_main_where_it_was(
    checkout: Path,
) -> None:
    """Take the tag back and leave main alone, so that the command can be given again."""
    run = publish.survey(checkout, "release", "1.1", TODAY)
    _, commit = publish.copy(checkout, run, cut_day())
    before = head(checkout)
    git(checkout, "remote", "set-url", "--push", "origin", "/nowhere.git")
    with pytest.raises(publish.RefusalError):
        publish.land(checkout, run, commit)
    assert head(checkout) == before
    assert git(checkout, "tag", "--list") == "v1.0"
    assert publish.survey(checkout, "release", "1.1", TODAY) == run


def test_a_second_preview_of_a_day_takes_the_place_of_the_first(
    checkout: Path, origin: Path, github: set[str]
) -> None:
    """Tag and push a preview, and move its tag where a later one of the same day is made."""
    first = publish.survey(checkout, "preview", None, TODAY)
    publish.land(checkout, first, first.base)
    assert on_github(origin, "preview-2026-12-29") == first.base
    github.add("preview-2026-12-29")
    later = add_commit(checkout)
    second = publish.survey(checkout, "preview", None, TODAY)
    publish.land(checkout, second, second.base)
    assert on_github(origin, "preview-2026-12-29") == later
    assert on_github(origin, "main") == later
    assert "preview-2026-12-29" not in github


# Settings


def test_a_setting_is_read_from_the_environment_before_the_file(
    checkout: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Read KEY=value lines, without comments and quotes, and prefer the environment."""
    (checkout / "local.env").write_text(
        '# A comment\nAPPLE_TEAM_ID="TEAM"\nHOOK = https://example.com/a=b\n\n'
    )
    assert publish.setting(checkout, "local.env", "APPLE_TEAM_ID") == "TEAM"
    assert publish.setting(checkout, "local.env", "HOOK") == "https://example.com/a=b"
    assert publish.setting(checkout, "none.env", "APPLE_TEAM_ID") == ""
    monkeypatch.setenv("APPLE_TEAM_ID", "OTHER")
    assert publish.setting(checkout, "local.env", "APPLE_TEAM_ID") == "OTHER"


def test_every_site_is_built_anew_also_after_one_that_fails(
    checkout: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Run the deploy recipe of each site in the checkout and name the sites that failed."""
    ran = []

    def passes(arguments: list[str], cwd: Path) -> bool:
        """Write down the command, and fail for the website."""
        ran.append((arguments, cwd))
        return "website" not in arguments

    monkeypatch.setattr(publish, "passes", passes)
    assert publish.rebuild(checkout, publish.Quiet()) == ["website"]
    assert ran == [
        (["just", "website", "deploy"], checkout),
        (["just", "companion", "deploy"], checkout),
    ]
