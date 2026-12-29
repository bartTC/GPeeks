"""Run python3 Tests/test_publish.py: what Tools/publish.py does with a checkout, short of GitHub and Apple."""

import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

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


class PublishTests(unittest.TestCase):
    """Test Tools/publish.py on a repository made for the test, with a repository beside it as GitHub."""

    def setUp(self) -> None:
        """Make a checkout of main with 1.0 released and tagged, and its origin."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        base = Path(folder.name).resolve()
        # The settings of whoever runs the tests (signing, hooks, a default branch) stay out.
        settings = base / "gitconfig"
        settings.write_text("[user]\n\tname = Test\n\temail = test@example.com\n")
        environment = {"GIT_CONFIG_GLOBAL": str(settings), "GIT_CONFIG_NOSYSTEM": "1"}
        previous = {key: os.environ.get(key) for key in environment}
        os.environ.update(environment)
        self.addCleanup(self.restore, previous)

        self.origin = base / "origin.git"
        git(
            base, "init", "--quiet", "--bare", "--initial-branch=main", str(self.origin)
        )
        self.checkout = base / "checkout"
        git(base, "clone", "--quiet", str(self.origin), str(self.checkout))
        git(self.checkout, "checkout", "--quiet", "-b", "main")
        (self.checkout / "Tools").mkdir()
        shutil.copy(ROOT / "Tools/release.py", self.checkout / "Tools/release.py")
        (self.checkout / "CHANGELOG.md").write_text(CHANGELOG)
        (self.checkout / "Info.plist").write_text(PLIST)
        (self.checkout / ".gitignore").write_text(".worktrees/\n")
        git(self.checkout, "add", ".")
        git(self.checkout, "commit", "--quiet", "-m", "GPeeks 1.0")
        git(self.checkout, "tag", "--annotate", "v1.0", "--message", "GPeeks 1.0")
        git(self.checkout, "push", "--quiet", "origin", "main", "v1.0")

        # The tags GitHub has a release of.
        self.github = {"v1.0"}
        original = publish.published, publish.unpublish
        publish.published = lambda _checkout, tag: tag in self.github
        publish.unpublish = self.unpublish
        self.addCleanup(self.restore_functions, original)

    @staticmethod
    def restore(previous: dict[str, str | None]) -> None:
        """Put the environment back as it was."""
        for key, value in previous.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value

    @staticmethod
    def restore_functions(original: tuple) -> None:
        """Put the functions that reach GitHub back."""
        publish.published, publish.unpublish = original

    def unpublish(self, checkout: Path, tag: str) -> None:
        """Do what gh release delete --cleanup-tag does: the release and its tag on GitHub go."""
        self.github.discard(tag)
        git(checkout, "push", "--quiet", "origin", f":refs/tags/{tag}")

    def commit(self, name: str = "later.txt") -> str:
        """Add a commit to main of the checkout and return it."""
        (self.checkout / name).write_text("later\n")
        git(self.checkout, "add", name)
        git(self.checkout, "commit", "--quiet", "-m", f"Add {name}")
        return git(self.checkout, "rev-parse", "HEAD")

    def head(self, folder: Path | None = None) -> str:
        """Return the commit a folder has checked out; the checkout's without one."""
        return git(folder or self.checkout, "rev-parse", "HEAD")

    def on_github(self, name: str) -> str:
        """Return the commit a branch or tag of the origin points to, or nothing where it has none."""
        found = subprocess.run(
            ["git", "rev-parse", "--quiet", "--verify", name + "^{commit}"],
            cwd=self.origin,
            capture_output=True,
            text=True,
            check=False,
        )
        return found.stdout.strip()

    def refused(self, mode: str, version: str | None = None) -> str:
        """Return the reason a run of that kind is refused."""
        with self.assertRaises(publish.RefusalError) as refusal:
            publish.survey(self.checkout, mode, version, TODAY)
        return str(refusal.exception)

    # What a run is of

    def test_a_new_release_starts_from_main_and_makes_its_commit(self) -> None:
        """Take main as the base of a version that has no tag, with a release commit to make."""
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        self.assertEqual(run.base, self.head())
        self.assertEqual((run.tag, run.cut, run.title), ("v1.1", True, "GPeeks 1.1"))

    def test_a_version_that_has_its_tag_is_refused_also_without_a_release(
        self,
    ) -> None:
        """Refuse a version whose tag is set, whether or not GitHub has a release of it."""
        self.commit("release.txt")
        git(self.checkout, "tag", "--annotate", "v1.1", "--message", "GPeeks 1.1")
        git(self.checkout, "push", "--quiet", "origin", "main", "v1.1")
        self.assertIn("v1.1", self.refused("release", "1.1"))

    def test_a_version_that_is_in_the_changelog_is_refused(self) -> None:
        """Refuse a version that has its section in the changelog and no tag."""
        subprocess.run(
            [sys.executable, "-I", "Tools/release.py", "cut", "1.1"],
            cwd=self.checkout,
            check=True,
        )
        git(self.checkout, "commit", "--quiet", "-am", "GPeeks 1.1")
        git(self.checkout, "push", "--quiet", "origin", "main")
        self.assertIn("[1.1]", self.refused("release", "1.1"))

    def test_nothing_is_released_twice(self) -> None:
        """Refuse a version that is released."""
        self.assertIn("v1.0", self.refused("release", "1.0"))

    def test_a_release_needs_main_with_nothing_uncommitted_and_all_of_github(
        self,
    ) -> None:
        """Refuse a release with changes in the tree, off main, behind GitHub or with a bad version."""
        self.assertIn("two or three numbers", self.refused("release", "v1.1"))
        other = self.checkout.parent / "other"
        git(self.checkout.parent, "clone", "--quiet", str(self.origin), str(other))
        (other / "theirs.txt").write_text("theirs\n")
        git(other, "add", ".")
        git(other, "commit", "--quiet", "-m", "Theirs")
        git(other, "push", "--quiet", "origin", "main")
        self.assertIn("commits that are not here", self.refused("release", "1.1"))
        git(self.checkout, "pull", "--quiet", "--rebase", "origin", "main")
        git(self.checkout, "checkout", "--quiet", "-b", "side")
        self.assertIn("made on main", self.refused("release", "1.1"))
        self.assertIn("made on main", self.refused("preview"))
        (self.checkout / "Info.plist").write_text(PLIST + "\n")
        for mode in ("release", "preview", "dry-run"):
            with self.subTest(mode=mode):
                self.assertIn("tree has changes", self.refused(mode, "1.1"))

    def test_a_dry_run_is_of_whatever_is_checked_out(self) -> None:
        """Take the commit of another branch for a dry run, with no tag to set."""
        git(self.checkout, "checkout", "--quiet", "-b", "side")
        commit = self.commit()
        run = publish.survey(self.checkout, "dry-run", None, TODAY)
        self.assertEqual((run.base, run.tag, run.cut), (commit, None, False))

    def test_a_preview_is_named_after_the_day_and_replaces_that_days(self) -> None:
        """Name the tag of a preview after today and say whether GitHub has one of today."""
        run = publish.survey(self.checkout, "preview", None, TODAY)
        self.assertEqual(
            (run.tag, run.cut, run.replaces), ("preview-2026-12-29", False, False)
        )
        self.assertEqual(run.title, "GPeeks Preview 2026-12-29")
        self.github.add("preview-2026-12-29")
        self.assertTrue(publish.survey(self.checkout, "preview", None, TODAY).replaces)

    # The checkout a run is tested and built in

    def cut_day(self) -> str:
        """Return the day Tools/release.py writes into the changelog today."""
        return publish.dt.datetime.now().astimezone().date().isoformat()

    def test_the_release_commit_is_made_beside_main_and_main_stays(self) -> None:
        """Make the release commit in the copy: main, its tree and its tags are as before."""
        before = self.head()
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        folder, commit = publish.copy(self.checkout, run, self.cut_day())
        self.assertEqual(folder, self.checkout / ".worktrees/release-1.1")
        self.assertEqual(git(folder, "rev-parse", "HEAD^"), before)
        self.assertEqual(self.head(folder), commit)
        self.assertIn("### [1.1] - ", (folder / "CHANGELOG.md").read_text())
        self.assertIn("<string>1.1</string>", (folder / "Info.plist").read_text())
        self.assertEqual(self.head(), before)
        self.assertEqual(git(self.checkout, "status", "--porcelain"), "")
        self.assertEqual((self.checkout / "CHANGELOG.md").read_text(), CHANGELOG)
        self.assertEqual(git(self.checkout, "tag", "--list"), "v1.0")

    def test_the_copy_is_kept_for_the_same_commit_and_made_anew_for_another(
        self,
    ) -> None:
        """Use the checkout of an earlier run again until main, or the day, is another."""
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        folder, commit = publish.copy(self.checkout, run, self.cut_day())
        (folder / "built").write_text("what a build left\n")
        self.assertEqual(
            publish.copy(self.checkout, run, self.cut_day()), (folder, commit)
        )
        self.assertTrue((folder / "built").exists())
        # The changelog of the copy names the day it was cut, which is no longer today.
        publish.copy(self.checkout, run, "2099-01-01")
        self.assertFalse((folder / "built").exists())
        (folder / "built").write_text("what a build left\n")
        later = self.commit()
        git(self.checkout, "push", "--quiet", "origin", "main")
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        folder, commit = publish.copy(self.checkout, run, self.cut_day())
        self.assertFalse((folder / "built").exists())
        self.assertEqual(git(folder, "rev-parse", "HEAD^"), later)

    def test_a_release_without_a_summary_is_refused_and_main_stays(self) -> None:
        """Refuse where Tools/release.py refuses the changelog, with its reason."""
        (self.checkout / "CHANGELOG.md").write_text(
            CHANGELOG.replace("Tracks open in every case.\n\n", "")
        )
        git(self.checkout, "commit", "--quiet", "-am", "No summary")
        git(self.checkout, "push", "--quiet", "origin", "main")
        before = self.head()
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        with self.assertRaises(publish.RefusalError) as refusal:
            publish.copy(self.checkout, run, self.cut_day())
        self.assertIn("no summary above its list", str(refusal.exception))
        self.assertEqual(self.head(), before)

    def test_a_dry_run_is_copied_as_it_is(self) -> None:
        """Check out the commit itself for a dry run, with no commit added."""
        run = publish.survey(self.checkout, "dry-run", None, TODAY)
        folder, commit = publish.copy(self.checkout, run, TODAY)
        self.assertEqual((self.head(folder), commit), (self.head(), self.head()))

    # The steps

    def steps(self, *commands: str) -> tuple[publish.Step, ...]:
        """Return one step for each shell command, named a, b, c and so on."""
        return tuple(
            publish.Step("abcdef"[index], f"Step {index}", "", (("sh", "-c", command),))
            for index, command in enumerate(commands)
        )

    def work(self, steps: tuple[publish.Step, ...], commit: str = "one") -> tuple:
        """Run the steps in the checkout and return the failed log and how each step ended."""
        recorder = Recorder()
        last = publish.work(
            steps,
            self.checkout,
            publish.Ledger(self.checkout, commit),
            logs=self.checkout.parent / "logs",
            notary={"APPLE_ID": "somebody"},
            display=recorder,
        )[-1]
        return last.log if last.state == "failed" else None, recorder.ended

    def test_the_first_failed_step_ends_the_run_and_its_output_is_kept(self) -> None:
        """Stop at the step that fails, run none after it, and keep what it printed."""
        failed, ended = self.work(
            self.steps("echo first", "echo broken; exit 3", "touch ../third")
        )
        self.assertEqual(ended, [("a", "passed"), ("b", "failed")])
        self.assertFalse((self.checkout.parent / "third").exists())
        self.assertIn("broken", failed.read_text())

    def test_the_tests_alone_all_run_also_after_one_that_fails(self) -> None:
        """Run every step of a run of the tests, write nothing down, and say how each ended."""
        steps = self.steps("echo first", "echo broken; exit 3", "echo third")
        for _ in range(2):
            results = publish.work(
                steps,
                self.checkout,
                publish.NoLedger(),
                logs=self.checkout.parent / "logs",
                notary={},
                display=Recorder(),
                through=True,
            )
            self.assertEqual(
                [(result.step.key, result.state) for result in results],
                [("a", "passed"), ("b", "failed"), ("c", "passed")],
            )
        self.assertIn("broken", results[1].log.read_text())

    def test_a_step_with_several_commands_stops_at_the_one_that_fails(self) -> None:
        """Run the commands of a step in order and none after one that fails."""
        step = publish.Step(
            "a", "Step", "", (("sh", "-c", "exit 1"), ("sh", "-c", "touch ../second"))
        )
        failed, _ = self.work((step,))
        self.assertIsNotNone(failed)
        self.assertFalse((self.checkout.parent / "second").exists())

    def test_what_passed_is_not_run_again_for_the_same_commit(self) -> None:
        """Skip the steps that passed when the run is repeated, and run them for another commit."""
        count = self.checkout.parent / "count"
        gate = self.checkout.parent / "gate"
        steps = self.steps(f"echo run >> {count}", f"test -f {gate}")
        self.assertIsNotNone(self.work(steps)[0])
        gate.write_text("")
        failed, ended = self.work(steps)
        self.assertIsNone(failed)
        self.assertEqual(ended, [("a", "skipped"), ("b", "passed")])
        self.assertEqual(count.read_text(), "run\n")
        _, ended = self.work(steps, commit="two")
        self.assertEqual(ended, [("a", "passed"), ("b", "passed")])
        self.assertEqual(count.read_text(), "run\nrun\n")

    def test_only_the_notary_steps_get_the_credentials(self) -> None:
        """Hand the credentials of the notary service to the steps that are marked for them."""
        seen = self.checkout.parent / "seen"
        command = ("sh", "-c", f"(printenv APPLE_ID || echo none) >> {seen}")
        os.environ.pop("APPLE_ID", None)
        self.work(
            (
                publish.Step("a", "Test", "", (command,)),
                publish.Step("b", "Notarize", "", (command,), notary=True),
            )
        )
        self.assertEqual(seen.read_text(), "none\nsomebody\n")

    def test_the_tests_come_before_the_build(self) -> None:
        """Build and notarize only after every test, and each step once."""
        keys = [step.key for step in publish.STEPS]
        self.assertEqual(len(keys), len(set(keys)))
        self.assertLess(keys.index("parity"), keys.index("build"))
        self.assertEqual(keys[-4:], ["build", "notarize-app", "dmg", "notarize-dmg"])
        self.assertEqual(
            [step.key for step in publish.STEPS if step.notary],
            ["notarize-app", "notarize-dmg"],
        )

    # Publishing

    def test_a_release_brings_its_commit_and_tag_to_main_here_and_on_github(
        self,
    ) -> None:
        """Move main to the tested commit, tag it and push both."""
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        _, commit = publish.copy(self.checkout, run, self.cut_day())
        publish.land(self.checkout, run, commit)
        self.assertEqual(self.head(), commit)
        self.assertEqual(git(self.checkout, "branch", "--show-current"), "main")
        self.assertEqual(git(self.checkout, "rev-parse", "v1.1^{commit}"), commit)
        self.assertEqual(self.on_github("main"), commit)
        self.assertEqual(self.on_github("v1.1"), commit)

    def test_nothing_is_published_when_main_changed_after_the_tests(self) -> None:
        """Refuse to publish where main is no longer the commit that was tested from."""
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        _, commit = publish.copy(self.checkout, run, self.cut_day())
        before = self.on_github("main")
        later = self.commit()
        with self.assertRaises(publish.RefusalError) as refusal:
            publish.land(self.checkout, run, commit)
        self.assertIn("main has changed", str(refusal.exception))
        self.assertEqual(self.head(), later)
        self.assertEqual(git(self.checkout, "tag", "--list"), "v1.0")
        self.assertEqual((self.on_github("main"), self.on_github("v1.1")), (before, ""))

    def test_a_push_that_github_refuses_leaves_no_tag_and_main_where_it_was(
        self,
    ) -> None:
        """Take the tag back and leave main alone, so that the command can be given again."""
        run = publish.survey(self.checkout, "release", "1.1", TODAY)
        _, commit = publish.copy(self.checkout, run, self.cut_day())
        before = self.head()
        git(self.checkout, "remote", "set-url", "--push", "origin", "/nowhere.git")
        with self.assertRaises(publish.RefusalError):
            publish.land(self.checkout, run, commit)
        self.assertEqual(self.head(), before)
        self.assertEqual(git(self.checkout, "tag", "--list"), "v1.0")
        self.assertEqual(publish.survey(self.checkout, "release", "1.1", TODAY), run)

    def test_a_second_preview_of_a_day_takes_the_place_of_the_first(self) -> None:
        """Tag and push a preview, and move its tag where a later one of the same day is made."""
        first = publish.survey(self.checkout, "preview", None, TODAY)
        publish.land(self.checkout, first, first.base)
        self.assertEqual(self.on_github("preview-2026-12-29"), first.base)
        self.github.add("preview-2026-12-29")
        later = self.commit()
        second = publish.survey(self.checkout, "preview", None, TODAY)
        publish.land(self.checkout, second, second.base)
        self.assertEqual(self.on_github("preview-2026-12-29"), later)
        self.assertEqual(self.on_github("main"), later)
        self.assertNotIn("preview-2026-12-29", self.github)

    # Settings

    def test_a_setting_is_read_from_the_environment_before_the_file(self) -> None:
        """Read KEY=value lines, without comments and quotes, and prefer the environment."""
        (self.checkout / "local.env").write_text(
            '# A comment\nAPPLE_TEAM_ID="TEAM"\nHOOK = https://example.com/a=b\n\n'
        )
        self.assertEqual(
            publish.setting(self.checkout, "local.env", "APPLE_TEAM_ID"), "TEAM"
        )
        self.assertEqual(
            publish.setting(self.checkout, "local.env", "HOOK"),
            "https://example.com/a=b",
        )
        self.assertEqual(
            publish.setting(self.checkout, "none.env", "APPLE_TEAM_ID"), ""
        )
        os.environ["APPLE_TEAM_ID"] = "OTHER"
        self.addCleanup(os.environ.pop, "APPLE_TEAM_ID", None)
        self.assertEqual(
            publish.setting(self.checkout, "local.env", "APPLE_TEAM_ID"), "OTHER"
        )

    def test_the_deploy_hooks_are_a_list_separated_by_commas(self) -> None:
        """Read every address of the list, in its order, and none where there is no list."""
        os.environ.pop(publish.HOOK_KEY, None)
        self.assertEqual(publish.deploy_hooks(self.checkout), [])
        os.environ[publish.HOOK_KEY] = "https://example.com/a, https://example.com/b,,"
        self.addCleanup(os.environ.pop, publish.HOOK_KEY, None)
        self.assertEqual(
            publish.deploy_hooks(self.checkout),
            ["https://example.com/a", "https://example.com/b"],
        )

    def test_every_deploy_hook_is_called_also_after_one_that_fails(self) -> None:
        """Send a POST to each address and name by number the ones that failed."""
        called = []

        class Answer:
            """What a hook that works answers with."""

            def __enter__(self) -> None:
                """Open nothing."""

            def __exit__(self, *_: object) -> None:
                """Close nothing."""

        def urlopen(request: publish.urllib.request.Request, timeout: int) -> Answer:  # noqa: ARG001
            """Write down the call, and fail for the hook named broken."""
            called.append((request.get_method(), request.full_url))
            if "broken" in request.full_url:
                raise OSError
            return Answer()

        original = publish.urllib.request.urlopen
        publish.urllib.request.urlopen = urlopen
        self.addCleanup(setattr, publish.urllib.request, "urlopen", original)
        failed = publish.call_hooks(
            [
                "https://example.com/a",
                "https://example.com/broken",
                "https://example.com/c",
            ]
        )
        self.assertEqual(failed, [2])
        self.assertEqual(
            called,
            [
                ("POST", "https://example.com/a"),
                ("POST", "https://example.com/broken"),
                ("POST", "https://example.com/c"),
            ],
        )


if __name__ == "__main__":
    unittest.main()
