# Working on GPeeks

How to build, try and test GPeeks, and what a change has to bring with it. See
[Architecture](Documentation/architecture.md) for how the code is organised.

For a first run: install the tools below, then use `just run`. For a change:
find the relevant code, make the change with its tests and documentation, and
run the checks before committing. Use `GPeeksTest.app` for automated UI checks
so the user's app and settings are left alone. The complete recipe and
command-line references are at the end.

## Setting up

- macOS 14 or later and the Xcode command line tools (`xcode-select --install`).
  Full Xcode is not needed; it only adds the app icon, which `actool` compiles.
- [`just`](https://just.systems) for the recipes and
  [`pre-commit`](https://pre-commit.com) for the hooks:
  `brew install just pre-commit`, then once `pre-commit install`.
- [`uv`](https://docs.astral.sh/uv/) for the translation recipes, which show
  their tables with Rich and fetch it themselves: `brew install uv`.

There is nothing else to install: the package has no dependencies.

## What is where

| Folder              | What is in it                                                                                                                                                 |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Sources/GPeeks`    | All the code, in one flat folder.                                                                                                                             |
| `Tests/GPeeksTests` | The tests.                                                                                                                                                    |
| `Fixtures`          | Made-up GPX files of every kind GPeeks has met or may meet, and `make.py`, which writes them.                                                                 |
| `Resources`         | The translations (`de.lproj`, `en.lproj`).                                                                                                                    |
| `Documentation`     | What the code cannot say for itself. In English.                                                                                                              |
| `Tools`             | `build.sh`, `uitest`, `screenshots` and, for a release, `release.py`, `dmg.sh`, `dmg-window.sh` and `notarize.sh`: the scripts behind the recipes.            |
| `Screenshots`       | `scenes.txt`, which says what the pictures of GPeeks show, the route they are taken of, and the pictures themselves, in `en`: they are taken in English only. |
| `Website`           | The website, an Astro site; everything of Node is in this folder.                                                                                             |
| `Contrib/Skills`    | `gpeeks`, a skill for an assistant, with two Python scripts that write the file format.                                                                       |
| `Shared`            | Original artwork, web icons and the Mac app icon and disk image layout in `Shared/Mac/`.                                                                      |

## What a change brings with it

| A change to                                                                            | also changes                                                                                                                                      |
| -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| the file format                                                                        | `Documentation/file-format.md` and `Contrib/Skills/gpeeks` (the skill's text and its two scripts)                                                 |
| a number of the time estimate (`RideModel.swift`: `RideModel`, `FootModel`)            | `Documentation/time-estimate.md` and `Contrib/Skills/gpeeks/set_settings.py`                                                                      |
| how a number is worked out (climbs, heights, surface, supply, opening hours, daylight) | its document under `Documentation/`                                                                                                               |
| a server GPeeks talks to                                                               | `Services.swift`, `Credits` in the same file, and `Documentation/external-services.md`                                                            |
| what is kept on disk                                                                   | `Documentation/data-on-disk.md`                                                                                                                   |
| a tool for an assistant, or one of its arguments (`MCPTools.swift`)                    | its description in `MCPTools.definitions`, its row in `Documentation/mcp-server.md`, and `Contrib/Skills/gpeeks/SKILL.md` where it names the tool |
| a prompt for an assistant (`MCPPrompts.swift`), or a tool a prompt names               | the text in `MCPPrompts`, its row in `Documentation/mcp-server.md`, and `MCPPromptsTests`                                                         |
| a text in the interface                                                                | its line in every translation, `Resources/<language>.lproj/Localizable.strings`                                                                   |
| something GPeeks is known to get wrong                                                 | `Documentation/known-issues.md` and `KnownIssuesTests.swift`                                                                                      |
| a word for a thing                                                                     | `Documentation/glossary.md`                                                                                                                       |

GPeeks is published, from version 1.0 on: the file format and the settings are
fixed. A change to either has to keep reading what a released version wrote, and
needs a release, whose changelog names it.

## Changelog

Record changes people will notice in `CHANGELOG.md`. Describe the effect in one
short English sentence per change, even if it took several commits. Leave out
website changes and internal maintenance.

Not every commit needs an entry. Write it once the work on a problem or a
feature is done, and name that problem or feature, not the steps on the way. A
fix to something that was not yet published needs none.

Each app has its own list, with the newest change at the top:

- **Mac app.** `### [Unreleased]` under `## Mac`. The change reaches people with
  the next release.
- **Companion.** `## Companion`. The change is live once it is pushed.
- **GPeeks skill.** `## Skill`. Explain what someone who already has the skill
  gains by installing the new download. Leave out the version in its manifest,
  which also goes up for changes nobody notices.

Start with the date, for Companion and the skill the day the change went live,
and repeat it for each change that day. Then use a verb such as Added, Fixed,
Improved, Changed or Removed. Enter a shared feature once for each app and
describe what changes there.

```markdown
- [2027-01-05] Added a search for waypoints by name or note.
```

Only the Mac app has versions. Before a release, write a summary above the list
under `### [Unreleased]`: a few sentences for somebody who has not followed the
single changes. The list stays below it.

## Tests

The tests are written with Swift Testing (`import Testing`), not XCTest, which
needs full Xcode. They open no window, use no network and read none of the app's
settings.

- **Every bug gets a test.** Before a bug is fixed, a test is written that fails
  because of it and is seen to fail; then the bug is fixed, and the test stays.
  Where a bug cannot be reached by a test yet, the change says so plainly, and
  says what would have to change for it to be reachable.
- **New logic comes with its tests**: reading, writing, working something out.
- **A test says what must be so**, worked out by hand. It does not copy what the
  code gives today.
- **The report of a change names its tests**, says whether they were seen to
  fail first, and says what was only tried by hand.
- `ViewerModel` is tested without a window (`ViewerModelTests`): what a view
  would call is called, and what it would read is checked. The settings such a
  test depends on are pinned in `TestDefaults` (`Fixture.swift`), so that a run
  does not depend on the one before. One of them is `unattended`: with it the
  model asks no question (unsaved changes, a file changed by another program),
  so that no test waits at a dialog nobody answers.
- The suites run one after the other, inside `AllTests`: they share what is
  global in the app (`Format.timeZone`, UserDefaults).
- What `Documentation/known-issues.md` lists is in `KnownIssuesTests.swift` as a
  test of how it should be, inside `withKnownIssue`. Such a test fails once the
  issue is fixed: then it moves to the suite it belongs to, and the issue leaves
  the list.

### Fixtures

The files for the tests are made up, so that every number a test expects can be
worked out from their description: in `Fixture.swift` what a single test needs,
in `Fixtures/` the archive.

`Fixtures/` is for trying things by hand as much as for the tests.
`Fixtures/README.md` says what each file is and what to look at;
`FixtureFilesTests` opens every one, all the way to the map, and says what
GPeeks is to make of it. A situation that showed a bug, or that was tried by
hand, becomes a file there: add it to `make.py`, run `just fixtures`, and say in
the test what is expected.

`just fixture` opens a copy in a folder of its own, so that what GPeeks saves
does not go into `Fixtures/`. A fixture opened some other way is written into
like any file: `just fixtures-reset` brings the files back.

### The map

Whenever something on the map changes, only what has gone is taken off and only
what is new is put on. `removeAnnotations(all)` followed by
`addAnnotations(all)` makes everything on the map flicker once, at every click.
`MapUpdateTests` holds this rule: it brings a map in no window up to date and
looks at which annotations and overlays were replaced. A new kind of thing on
the map, and a new setting that changes what the map shows, gets its test there.
[Architecture](Documentation/architecture.md#the-map) has the reasons.

## Trying it in the app

What only shows in a window (layout, what a click does, what the map draws after
a swipe) is tried in `GPeeksTest.app`. It is the same code built with
`-DTESTHOOKS`, which adds `TestHooks.swift`: the app listens on a socket, takes
one command per line and answers in JSON.

```sh
just test-app && just ui start file.gpx
just ui map pan 0.5 0      # or: map zoom 0.5, drag, scroll, click, zoom, waypoint add …
just ui state              # what the model and the map hold, as JSON
just ui shot out.png       # a picture of its window
just ui stop
```

- `just ui help` lists the commands. A check that needs something the app cannot
  be told or asked yet gets a new command in `TestHooks.swift`.
- The test app is another app to the system (`app.gpeeks.GPeeks.test`): it has
  settings of its own, which every start resets, it stays in the background, and
  its mouse events go into its own queue. It is started unattended and asks no
  question (unsaved changes, a file changed by another program), which nobody
  would answer. Clicks, keys and scrolls are never sent to the screen (System
  Events, a `CGEvent` posted to the system): they would land in whatever is in
  front.
- MapKit draws neither map nor track while a window is wholly covered; `state`
  says whether the window is visible. A picture of a covered window proves
  nothing about the map.
- Stop it when the check is done.

## The interface

- **No grey text on the map.** Labels, units and legends on the map, and on the
  material panels over it, have the full text colour: grey on grey cannot be
  read. In an ordinary window, such as the side panel's list, grey is fine.
- **No explaining text in a view.** A view shows data, with short labels and
  column titles. What a view is for, where its data comes from and why it is so
  belongs in `Documentation/`, or in a tooltip at most. A short text that tells
  the athlete what something means for them, or what to do where a view is still
  empty, is fine.

## Style and commits

- `swift format` with the rules in `.swift-format` formats the code; the hooks
  run it, the linter and the tests at each commit, and GitHub runs the linter
  and the tests again at each push and pull request, and opens every fixture in
  the app as `just smoke` does in [Test App](.github/workflows/test-app.yml).
- [Test Companion](.github/workflows/test-companion.yml) runs the
  [Companion tests](Companion/README.md#tests) and compares GPX results with the
  Mac app. The app release calls only Test App.
- [Test Website](.github/workflows/test-website.yml) builds the site and checks
  release history, metadata, interactions and accessibility. Run
  `just site-test` locally with [WebKit installed](Website/README.md#tests).
- [Test Skill](.github/workflows/test-skill.yml) checks the ZIP, versioning and
  both GPX scripts with Python. Run `just skill-zip` after editing the skill,
  then `just skill-test` to check the download.
- A comment says why something is so, or what cannot be seen from the code.
  `/housekeeping` (`.claude/skills/housekeeping`) is the clean-up pass that
  keeps naming, structure and comments alike.
- One commit for one change. Its message is a short title, 70 characters at
  most, that says what is so now, in the words of somebody who uses the app, and
  after an empty line a description as long as it takes: why it was done, what
  else was thought about, and what was decided not to do.
- Open work is in the GitHub issues.

## The licence of a contribution

GPeeks is under the GNU General Public License, version 3 or later
([LICENSE](https://github.com/bartTC/GPeeks/blob/main/LICENSE)). A contribution
comes in under the [MIT License](https://opensource.org/license/mit): by opening
a pull request you say that the change is yours to give and that you give it
under those terms. The project passes it on under the GPL, with everything else.

The wider licence on the way in keeps the project free to publish GPeeks where
the GPL alone does not fit, such as the Mac App Store, without asking everyone
who ever sent a change.

The name and the icon are no part of this: see
[TRADEMARKS.md](https://github.com/bartTC/GPeeks/blob/main/TRADEMARKS.md).

## Releasing

First write the [summary of the release](#changelog) and commit it. Without one,
`just release` stops before it changes anything. The GitHub release notes have
the summary and the list of the Mac app, without the dates. The heading “All
changes in detail” between the two is added on GitHub and on the website and is
not in the file. What is new in Companion and the skill never appears there.

Run `just release 1.0` on `main` with nothing uncommitted. It turns what is
under `[Unreleased]` in `CHANGELOG.md` into the section `[1.0]` of today, sets
the version 1.0 in `Info.plist`, commits both as “GPeeks 1.0” and tags that
commit `v1.0`. It then shows the page of the release and what GitHub will do,
and asks whether to push `main` and the tag. If you decline, the commit and tag
stay local. The recipe prints the commands to push or undo them later.

So one commit holds the version in all its places, and nothing is committed
after it.

The tag starts `.github/workflows/release.yml`, five jobs one after the other:

1. **check**: the tag, `Info.plist` and the changelog must name the same
   version, and the tag must be on `main`. A tag pushed without `just release`,
   with the changelog or `Info.plist` forgotten, ends the run here, within
   seconds.
2. **tests**: the workflow Test App (`test-app.yml`), as at every push: the
   tests, the linter, and every fixture in the app.
3. **build**: `just release-build` builds `GPeeks.app` for Apple silicon and
   Intel, with the number of commits as its build number, the hardened runtime
   and the Developer ID. `just notarize GPeeks.app` has Apple notarize it and
   staples the ticket to it, `just dmg` packs it into `GPeeks.dmg` beside a link
   to the Applications folder, and `just notarize GPeeks.dmg` does the same for
   the disk image.
4. **publish**: the release `v1.0`, titled “GPeeks 1.0”, with `GPeeks.dmg` and
   its text: a sentence on how to install GPeeks, then the section of the
   changelog under “Changelog”. `just release-notes 1.0` prints that text.
5. **website**: a deploy hook has Cloudflare build the website anew, so that
   what it says of the newest release is right. Without its secret the job only
   warns: the release is out by then.

A pull request that changes what builds a release (the workflow, `build.sh`,
`dmg.sh`, `notarize.sh`, the entitlements) is a rehearsal: it builds, signs and
notarizes with the version in `Info.plist` and keeps `GPeeks.dmg` as an artifact
of the run, without publishing anything. So is a run by hand of a branch
(Actions › Release › Run workflow).

The workflow needs these secrets of the repository:

| Secret                        | What it is                                                                                                                                                                                                                                                                |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `APPLE_CERTIFICATE_BASE64`    | The certificate _Developer ID Application_ with its private key, exported from Keychain Access as `.p12` and encoded with `base64 -i file.p12`. Certificate and key must be in the same keychain, or the `.p12` format cannot be chosen.                                  |
| `APPLE_CERTIFICATE_PASSWORD`  | The password given to the `.p12` at its export.                                                                                                                                                                                                                           |
| `APPLE_ID`                    | The Apple Account of the developer team.                                                                                                                                                                                                                                  |
| `APPLE_TEAM_ID`               | The ID of the team, ten characters, as in the name of the certificate.                                                                                                                                                                                                    |
| `APPLE_APP_SPECIFIC_PASSWORD` | An app-specific password of that Apple Account, for the notary service.                                                                                                                                                                                                   |
| `CLOUDFLARE_DEPLOY_HOOK`      | The address of a deploy hook of the Worker `gpeeks-website` for the branch `main`: in the Cloudflare dashboard under Workers & Pages › gpeeks-website › Settings › Builds › Deploy Hooks. The address is the password; a hook that leaked is deleted there and made anew. |

`just release-build` and `just dmg` work on a Mac whose keychain holds the
Developer ID too; `just notarize` there needs `APPLE_ID`, `APPLE_TEAM_ID` and
`APPLE_APP_PASSWORD` in the environment. `Tests/test_release.py` holds what
`Tools/release.py` makes of a changelog and `Info.plist`; GitHub runs it with
the tests.

## The recipes

Everything is run with `just`; `just` alone lists the recipes of the `Justfile`.
A helper that is needed again and again becomes a recipe there.

| Recipe                                                             | What it does                                                                                                                                                                                                                                                                                                                                                                                    |
| ------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `just run [file.gpx]`                                              | Builds and signs `GPeeks.app` in the root of the repository, quits the running one and opens the new one, with the file given or the one opened last.                                                                                                                                                                                                                                           |
| `just run-language en`                                             | The same, with the app in that language, for this start only.                                                                                                                                                                                                                                                                                                                                   |
| `just translation-check`                                           | Shows every text of the source beside its translations, a column for each language: all of them, or those named (`just translation-check de fr`). Marks with ✗ what is missing, left over or has other placeholders than the English text, and says last of each language whether it is complete. The texts are in the order of the source; `--asc` or `--desc` sorts them by the English text. |
| `just translation-new fr`                                          | Starts a language: `Resources/fr.lproj` with every text of the source, in English, to be translated.                                                                                                                                                                                                                                                                                            |
| `just build`                                                       | Only builds `GPeeks.app` (`Tools/build.sh`).                                                                                                                                                                                                                                                                                                                                                    |
| `just fixture <name>`                                              | Opens a copy of a fixture by a part of its name; without a name, lists them.                                                                                                                                                                                                                                                                                                                    |
| `just benchmark-calculations`                                      | Measures climbs and daylight on the UI actor in the isolated release test app, using a temporary generated plan; stops the app afterwards.                                                                                                                                                                                                                                                      |
| `just benchmark-file file.gpx`                                     | Measures GPX reading, writing and height replacement in a release build, without changing the input.                                                                                                                                                                                                                                                                                            |
| `just stats file.gpx`                                              | What the parser makes of a file, without a window.                                                                                                                                                                                                                                                                                                                                              |
| `just test [args]`                                                 | The tests; arguments go to `swift test`, as in `just test --filter MapUpdate`.                                                                                                                                                                                                                                                                                                                  |
| `just coverage [html]`                                             | Runs the tests and prints how much of each source file they ran; with `html`, writes a page with every line marked and opens it.                                                                                                                                                                                                                                                                |
| `just test-app`                                                    | Builds `GPeeksTest.app`, the build a test can drive.                                                                                                                                                                                                                                                                                                                                            |
| `just ui <command>`                                                | Drives `GPeeksTest.app` (`Tools/uitest`).                                                                                                                                                                                                                                                                                                                                                       |
| `just screenshot-window [scene]`                                   | Opens the English test app for a manual screenshot. The default `map` scene shows Iceland at 1160 × 770 points. Use `just screenshot-window climbs` for another scene. Close it with `just ui stop`.                                                                                                                                                                                            |
| `just screenshots [scene …]`                                       | Takes the pictures of GPeeks that `Screenshots/scenes.txt` describes, in English and with numbers and dates as its region writes them, into `Screenshots/en` (`Tools/screenshots`). Each is taken in `GPeeksTest.app`, started anew, and from the screen; `just ui scene` prints a scene for what was set up by hand in the app: the app comes to the front and takes the keyboard meanwhile.   |
| `just site-start`, `just site-build`, `just site-preview`          | Serves the website in `Website` for working on it; builds it into `Website/dist`; builds it and serves what was built.                                                                                                                                                                                                                                                                          |
| `just smoke`                                                       | Opens every fixture in `GPeeksTest.app`: it must still answer after each.                                                                                                                                                                                                                                                                                                                       |
| `just format`, `just lint`                                         | `swift format` by the rules in `.swift-format`, and what the formatter cannot fix.                                                                                                                                                                                                                                                                                                              |
| `just format-docs`, `just format-companion`, `just format-website` | Run Oxfmt on Markdown, Companion code or website code. The hooks use the same settings.                                                                                                                                                                                                                                                                                                         |
| `just hooks`                                                       | Every pre-commit hook, over all files.                                                                                                                                                                                                                                                                                                                                                          |
| `just check`                                                       | Format, lint, tests and smoke: before a commit that is more than a line.                                                                                                                                                                                                                                                                                                                        |
| `just fixtures`, `just fixtures-reset`                             | Writes the fixtures anew from `Fixtures/make.py`; brings them back as they are in git.                                                                                                                                                                                                                                                                                                          |
| `just fixture-large`                                               | Writes `Fixtures/large/monster.gpx`, a route of 3,262 km for trying a large file by hand; not in git, not tested.                                                                                                                                                                                                                                                                               |
| `just worktree <name>`                                             | Creates `.worktrees/<name>` on the branch `<name>`, new from `main` or the one there is, copies the ignored files listed in `.worktreeinclude` and installs the npm packages. `git worktree remove .worktrees/<name>` removes it; the branch stays.                                                                                                                                             |
| `just clean`                                                       | Removes what the builds made.                                                                                                                                                                                                                                                                                                                                                                   |
| `just release 1.0`                                                 | Turns `[Unreleased]` in the changelog into `[1.0]`, sets the version in `Info.plist`, commits and tags `v1.0`, and asks whether to push; the pushed tag publishes the release. See [Releasing](#releasing).                                                                                                                                                                                     |
| `just release-notes 1.0`                                           | Prints the page of the release 1.0: how to install GPeeks and the section `[1.0]` of the changelog, after checking that `Info.plist` has that version.                                                                                                                                                                                                                                          |
| `just release-build`                                               | Builds `GPeeks.app` as it is published: both architectures, the number of commits as build number, the Developer ID and the hardened runtime.                                                                                                                                                                                                                                                   |
| `just dmg`                                                         | Packs that build into `GPeeks.dmg`, beside a link to the Applications folder, with the window of `Shared/Mac/dmg`, and signs the disk image.                                                                                                                                                                                                                                                    |
| `just dmg-window`                                                  | Makes `Shared/Mac/dmg` anew, after the picture or the layout of that window changed: draws the picture and has the Finder arrange the window of a throwaway image, which shows on the screen for a moment.                                                                                                                                                                                      |
| `just notarize GPeeks.app`                                         | Has Apple notarize the app or `GPeeks.dmg` and staples the ticket to it.                                                                                                                                                                                                                                                                                                                        |

The build should not print concurrency warnings from `ViewerModel.swift`.

## Trying a real file without a window

The binary has command line modes that print what it worked out and open no
window. They are for trying a real file, and for what needs the network or the
map data on disk, which the tests do not use. They are at the end of
`Sources/GPeeks/main.swift`, each with a comment.

| Mode                              | What it prints                                                                                         |
| --------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `--stats file.gpx`                | Length, ascent, climbs, descents, waypoints, moving time; with the surface, where it was found before. |
| `--surface file.gpx`              | Downloads the map data if it is missing, reads the surface and prints the share of each kind.          |
| `--supply file.gpx`               | The places of supply found in the map data on disk, and the opening hours that could not be read.      |
| `--hours "Mo-Fr 08:00-18:00"`     | How GPeeks reads opening hours: a week, half hour by half hour.                                        |
| `--poi-test in.gpx out.gpx`       | Adds one waypoint of every kind: a file for trying what a GPS device makes of them.                    |
| `--edit-test in.gpx out.gpx`      | Changes the first waypoint as the editor would, writes, reads back and compares.                       |
| `--settings-test in.gpx out.gpx`  | Writes fixed settings into the file, reads back and compares.                                          |
| `--elevation-test in.gpx out.gpx` | Fetches heights for the file and writes them into a copy.                                              |

They are called as `GPeeks.app/Contents/MacOS/GPeeks --stats file.gpx`.

`--mcp` is no such mode: it is what an assistant starts to reach the running
app, and prints nothing for a person. See
[GPeeks and an AI assistant: the MCP server](Documentation/mcp-server.md).

## Measuring route calculations

`just benchmark-calculations` generates a temporary stress plan with 20,001
points and 1,000 planned stops, opens it in `GPeeksTest.app`, and reports median
times from seven recalculations of climbs and daylight on the main actor. It
then stops the test app and removes the plan. The user's GPeeks settings and
files are not changed. The `timings` command is only compiled into the test app.

This measures the calculation methods, including model updates, rather than
total UI latency or frame rendering. Compare the same input and build
configuration before and after a change; the stress plan is not a typical route
and the timings are not test thresholds. Its gentle gradients primarily stress
daylight and planned stops; use a route with qualifying climbs and repeated laps
to measure repeat matching. For another file, use `just ui start file.gpx`,
`just ui timings`, then `just ui stop` after building the test app.

The file benchmark also reports `write_heights`, a separate temporary write
replacing each point's height with its existing value (or zero when missing).
This measures the height-writing path without changing the input file; it is not
a measurement of terrain downloads.
