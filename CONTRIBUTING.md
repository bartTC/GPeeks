# Working on GPeeks

How to build, try and test GPeeks, and what a change has to bring with it. See
[Architecture](Documentation/architecture.md) for how the code is organised.

For a first run: install the tools below, then use `just mac run`. For a change:
find the relevant code, make the change with its tests and documentation, and
run the checks before committing. Use `GPeeksTest.app` for automated UI checks
so the user's app and settings are left alone. The recipe and command-line
references are at the end.

## Setting up

- macOS 14 or later and the Xcode command line tools (`xcode-select --install`).
  Full Xcode is not needed; it only adds the app icon, which `actool` compiles.
- [`just`](https://just.systems) 1.60 or later for the recipes and
  [`pre-commit`](https://pre-commit.com) for the hooks:
  `brew install just pre-commit`, then once `pre-commit install`.
- [`uv`](https://docs.astral.sh/uv/) for the translation tables, for the tests
  written in Python, which it fetches pytest for, and to install
  [`just-more`](https://pypi.org/project/just-more/) for the command menus. Run
  `brew install uv`, then `uv tool install just-more`. In the shell that runs
  `just`, `just-more --version` should print its version. If the shell cannot
  find it, run `uv tool update-shell` and open a new terminal. If it shows an
  older version, `type -a just-more` lists the installations in search order.

There is nothing else to install: the package has no dependencies.

## What is where

**Folder**

: **What is in it**

`Sources/GPeeks`

: All the code, in one flat folder.

`Tests/GPeeksTests`

: The tests.

`Fixtures`

: Made-up GPX files of every kind GPeeks has met or may meet, and `make.py`,
which writes them.

`Resources`

: The translations (`de.lproj`, `en.lproj`).

`Documentation`

: What the code cannot say for itself. In English.

`Tools`

: `build.sh`, `uitest`, `screenshots` and, for a release, `release.py`,
`dmg.sh`, `dmg-window.sh` and `notarize.sh`: the scripts behind the recipes.

`Screenshots`

: `scenes.txt`, which says what the pictures of GPeeks show, the route they are
taken of, and the pictures themselves, in `en`: they are taken in English only.

`Website`

: The Astro website, including its Node.js dependencies.

`Contrib/Skills`

: `gpeeks`, a skill for an assistant, with two Python scripts that write the
file format.

`Shared`

: Original artwork, web icons and the Mac app icon and disk image layout in
`Shared/Mac/`.

## What a change brings with it

**A change to**

: **also changes**

the file format

: `Documentation/file-format.md`, the schemas in `Documentation/schemas` and
`Contrib/Skills/gpeeks` (the skill's text and its two scripts)

the FIT course for a Garmin Edge (`FITCourse.swift`)

: `Documentation/fit-course.md`

a number of the time estimate (`RideModel.swift`: `RideModel`, `FootModel`)

: `Documentation/time-estimate.md` and `Contrib/Skills/gpeeks/set_settings.py`

how a number is worked out

: its document under `Documentation/` (climbs, heights, surface, supply, opening
hours, daylight)

a server GPeeks talks to

: `Services.swift`, `Credits` in the same file, and
`Documentation/external-services.md`

what is kept on disk

: `Documentation/data-on-disk.md`

a tool for an assistant, or one of its arguments (`MCPTools.swift`)

: its description in `MCPTools.definitions`, its row in
`Documentation/mcp-server.md`, and `Contrib/Skills/gpeeks/SKILL.md` where it
names the tool

a prompt for an assistant (`MCPPrompts.swift`), or a tool a prompt names

: the text in `MCPPrompts`, its row in `Documentation/mcp-server.md`, and
`MCPPromptsTests`

a text in the interface

: its line in every translation,
`Resources/<language>.lproj/Localizable.strings`

something GPeeks or Companion is known to get wrong

: [Known issues](Documentation/known-issues.md) and the affected app's tests.
When a [decision](Documentation/decisions.md) explains the limitation, link the
two sections and check their product labels and markers with
`just website test fast decisions.test.ts`.

a word for a thing

: `Documentation/glossary.md`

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

`just test` runs every test of the repository, of all its parts. Each part has
its own shorter commands in its menu.

The tests of the Mac app are written with Swift Testing (`import Testing`), not
XCTest, which needs full Xcode. They open no window, use no network and read
none of the app's settings.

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
  so that no test waits at a dialog nobody answers. The tests use no network and
  write to neither the settings nor the sockets of GPeeks or of the test app.
- The suites run one after the other, inside `AllTests`: they share what is
  global in the app (`Format.timeZone`, UserDefaults).
- Each Mac issue in `Documentation/known-issues.md`, including those shared with
  Companion, belongs in `KnownIssuesTests.swift` as a test of how it should be,
  inside `withKnownIssue`. Such a test fails once the issue is fixed: then it
  moves to the suite it belongs to, and the issue leaves the list.

### Fixtures

The files for the tests are made up, so that every number a test expects can be
worked out from their description: in `Fixture.swift` what a single test needs,
in `Fixtures/` the archive.

`Fixtures/` is for trying things by hand as much as for the tests.
`Fixtures/README.md` says what each file is and what to look at;
`FixtureFilesTests` opens every one, all the way to the map, and says what
GPeeks is to make of it; `QuickLookPreviewTests` holds each in a Quick Look
preview beside the same file in a window. A situation that showed a bug, or that
was tried by hand, becomes a file there: add it to `make.py`, run
`just gpx generate`, and say in the test what is expected.

`just gpx open <name>` opens a copy in a folder of its own, so that what GPeeks
saves does not go into `Fixtures/`. A fixture opened some other way is written
into like any file: `just gpx reset` brings the files back.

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
just mac build test && just mac ui start file.gpx
just mac ui map pan 0.5 0      # or: map zoom 0.5, drag, scroll, click, zoom, waypoint add …
just mac ui state              # what the model and the map hold, as JSON
just mac ui shot out.png       # a picture of its window
just mac ui stop
```

- `just mac ui help` lists the commands while the test app runs. A check that
  needs something the app cannot be told or asked yet gets a new command in
  `TestHooks.swift`.
- The test app is another app to the system (`app.gpeeks.GPeeks.test`): it has
  settings of its own, which every start resets, it stays in the background, and
  its mouse events go into its own queue. It shares the caches folder with
  GPeeks. It is started unattended and asks no question (unsaved changes, a file
  changed by another program), which nobody would answer. Clicks, keys and
  scrolls are never sent to the screen (System Events, a `CGEvent` posted to the
  system): they would land in whatever is in front.
- While the test app runs, `Tools/uitest` sends it commands through the socket
  `$TMPDIR/gpeeks-uitest/socket`. Its socket for assistants is
  `app.gpeeks.GPeeks.test.sock` in `~/Library/Application Support/GPeeks`,
  beside that of GPeeks.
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
  run it, the linter and the tests at each commit.
  [Test Mac](.github/workflows/test-app.yml) runs the linter and the tests again
  on GitHub and opens every fixture in the app as `just mac smoke` does, at each
  push and pull request that changes a file they read. Add a file outside the
  app to its `paths` when a test starts to read it.
- [Test command menus](.github/workflows/test-menu.yml) checks the menus in a
  temporary project without building any app.
- [Test Companion](.github/workflows/test-companion.yml) runs the
  [Companion tests](Companion/README.md#tests) on Linux.
- [Test Parity](.github/workflows/test-parity.yml) checks that both apps read
  the same GPX files alike, as
  [`just gpx parity`](Companion/README.md#gpx-parity) does.
- [Test Website](.github/workflows/test-website.yml) builds the website and
  checks release history, metadata, interactions and accessibility. Run
  `just website test` locally with [WebKit installed](Website/README.md#tests).
- [Test Skill](.github/workflows/test-skill.yml) checks the ZIP, versioning and
  both GPX scripts with Python. Run `just skill zip` after editing the skill,
  then `just skill test` to check the download.
- [Test Schema](.github/workflows/test-schema.yml) holds the schemas of the file
  format against the fixtures, what the skill writes and the tables of
  [the format reference](Documentation/file-format.md#the-schemas), as
  `just gpx schema-test` does. What the Mac writes is checked in Test Mac.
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
`just release publish` stops before it tests anything. The GitHub release notes
have the summary and the list of the Mac app, without the dates. The heading
“All changes in detail” between the two is added on GitHub and on the website
and is not in the file. What is new in Companion and the skill never appears
there.

A release is made on the Mac of the maintainer, with one command. Run
`just release publish 1.0` on `main` with nothing uncommitted. The shorter
`just release 1.0` runs the same recipe. It asks one question, before it
publishes. Until then nothing leaves the Mac, and `main` is as it was.

1. **Copy**: a checkout of its own, `.worktrees/release-1.0`, of the commit
   `main` is on. It has none of the ignored files of the working checkout. The
   release commit is made there: what is under `[Unreleased]` in `CHANGELOG.md`
   becomes the section `[1.0]` of today, `Info.plist` gets the version 1.0, and
   both are committed as “GPeeks 1.0”.
2. **Tests**: every test of the repository on that commit, with the commands of
   the [workflows](#style-and-commits): the tools (release, skill, schemas,
   menus), the Mac app (linter, tests, every fixture in the test app),
   Companion, the website, and the comparison of the Mac app with Companion.
3. **Build**: `GPeeks.app` for Apple silicon and Intel, with the number of
   commits as its build number, the hardened runtime and the Developer ID. Apple
   notarizes it and its ticket is stapled to it. It is packed into `GPeeks.dmg`
   beside a link to the Applications folder, and the disk image is notarized
   too.
4. **Question**: the page of the release is shown, with the question whether to
   publish it. After a no, the same command asks again without testing or
   building a second time.
5. **Publish**: `main` moves to the release commit, which gets the tag `v1.0`,
   and both are pushed in one push. The release `v1.0`, titled “GPeeks 1.0”, is
   made on GitHub with `GPeeks.dmg` and its installation instructions, map
   privacy notice and version-specific changelog. The list has Added, Improved,
   Changed, Removed and Fixed in this order. Keep the notice above “Changelog”
   so the website imports only the changes. `just release notes 1.0` prints that
   text. Last, `just website deploy` and `just companion deploy` are run:
   Cloudflare builds both anew, so that what they say of the newest release is
   right.

So one commit holds the version in all its places, nothing is committed after
it, and what is published is the commit that was tested.

A step that fails ends the run, with the end of its output and the path of its
log in `.worktrees/release-1.0.logs`. Run the same command again once it is
repaired: a step that passed is not run again for the same commit. A repair that
is committed to `main` makes another release commit, which is tested from the
start.

A version that has its tag, or its section in the changelog, is refused at once:
a version is released once, by one run. To release it anew, delete the tag here
and on GitHub and take the version out of `CHANGELOG.md` and `Info.plist` again.

Keep `GPeeksReaderLevel` and `GPeeksWriterLevel` in `Info.plist` in sync with
the GPX features supported by the Mac app. The release notes carry those levels
and the minimum macOS version in a hidden `gpeeks-update` comment. Preserve it
when editing a release. The [update feed](Website/README.md#mac-update-checks)
uses the values from the published release.

### Previews

`just release preview` publishes `main` as it is, between two releases. It runs
the same tests and the same build, without a release commit: the changelog and
`Info.plist` stay as they are, so the app has the version of the last release
and a higher build number. After the question it pushes `main` with the tag
`preview-2026-12-29`, named after the day, and makes a pre-release “GPeeks
Preview 2026-12-29” with what is under `[Unreleased]`. A second preview on the
same day replaces the first.

The website and the update check of the app leave pre-releases out. Somebody who
runs a preview is offered the next release as an update.

### Dry run

`just release dry-run` runs the tests and the build of the commit that is
checked out, on any branch, and publishes nothing. `GPeeks.dmg`, signed and
notarized, is put into the root of the repository. It is how a change to what
builds a release (`Tools/publish.py`, `build.sh`, `dmg.sh`, `notarize.sh`, the
entitlements, `QuickLook.plist`) is tried.

### What the Mac needs

**What**

: **Where it comes from**

The certificate _Developer ID Application_

: In the keychain, with its private key. It signs the app and the disk image.

Full Xcode

: The app icon is compiled with `actool`, which the command line tools alone do
not have.

`gh`, signed in

: `gh auth login`, with an account that may push to the repository and make
releases.

`APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD`

: The Apple Account of the developer team, the ID of the team (ten characters,
as in the name of the certificate) and an app-specific password of that account,
for the notary service.

`CLOUDFLARE_DEPLOY_HOOK` in `Website/.env.local` and `Companion/.env.local`

: The address of the deploy hook of Cloudflare Workers Builds for the branch
`main` of each Worker, from the Cloudflare dashboard under Workers & Pages › the
Worker › Settings › Builds › Deploy Hooks. `just website deploy` and
`just companion deploy` call it, and a release runs both. An address is a
password; a hook that leaked is deleted there and made anew. Without a hook the
release is published all the same, and the run says which site was not built.

The three Apple settings are read from the environment or from
`Sources/GPeeks/.env.local`, which git ignores; `.env.example` beside it is its
template. `just release build`, `just release dmg` and `just release notarize`
run single steps of the build in the working checkout.

Run `just release test` to test the release tools on temporary copies: what
`Tools/release.py` makes of the changelog and `Info.plist`, and what
`Tools/publish.py` does with a checkout. GitHub runs the same tests.

## The recipes

Run `just` for the top-level menus or `just help` to see all commands with
arguments and descriptions. Use `just default --tree` for the command tree. Each
menu opens its own help when called without arguments. For example, `just mac`
shows Mac commands, `just mac help translation` shows the translation commands
and `just help mac translation check` describes one command. Use `just --help`
for just itself.

### Tab completion

Run `just completions fish --install` once from a trusted checkout. In a new
Fish session, try Tab after `just companion test ` or `just mac help `. Fish
reads the current project's `just --dump` on demand. It reuses the suggestions
until the dump changes, including when switching worktrees. It runs no project
recipes. Other projects, file arguments and just options use native just
completion.

The installer puts `fish/vendor_completions.d/just.fish` and
`just-more/just-more` under `$XDG_DATA_HOME` (usually `~/.local/share`). It
leaves startup files alone. Run `just completions fish --uninstall` before
upgrading `just-more`, then install the completion again.

For a snapshot in the current session only, run `just completions fish | source`
or, in Zsh after `compinit`, `source <(just completions zsh)`. Reload a snapshot
after a menu change or when switching worktrees.

### Grouping related commands

The [Justfile](Justfile) imports one file per menu from [Just/](Just/). Each
file keeps the TOML menu and the recipes it calls together. For example,
[Just/Justfile.companion](Just/Justfile.companion) defines `just companion`.
Keep menu bodies literal TOML so
[just-more](https://github.com/bartTC/just-more#menu-configuration) can read
them from `just --dump` for help and completion.

Use `[positional-arguments]` and `[script("just-more")]` on a menu recipe. The
comment above the recipe is its summary in the overview, and `[group("Name")]`
puts it under a heading there. `default` in the root Justfile has no body; its
`--overview` option keeps the listing short.

Each word of a table's name is a word of the command: `[build.test]` is
`just mac build test`. A command either takes arguments or has commands below
it, so `just website test all [filters...]` is a command of its own next to
`just website test`.

Name the recipe behind a command `_<menu>_<command>`, such as `_mac_test-app`,
and mark it `[private]`. The underscore and the name of the menu keep a short
name such as `just build` from running the recipe of one app by accident.
Scripts and CI call these recipes, since they work without `just-more`: for
example, `just _mac_test-app` builds the same test app as `just mac build test`.
Use `just --list --include-private` to see these recipes. Run
`just repo test menu` to check the menus without building the apps.

### Recipe reference

**Recipe**

: **What it does**

`just test`

: Runs every test of the repository on the files as they are, committed or not:
first the pre-commit hooks over all files, then the tools, the Mac app,
Companion, the website and the comparison of the two apps. A hook that formats
rewrites the file it finds wrong. These are the tests of a
[release](#releasing). It lists them first, goes on after one that fails, and
lists at the end how each ended, with the path of the output of a failed one.

`just mac run [file.gpx]`

: Builds and signs `GPeeks.app` in the root of the repository, quits the running
one and opens the new one, with the file given or the one opened last.

`just mac run-language en`

: The same, with the app in that language, for this start only.

`just mac translation check`

: Shows every text of the source beside its translations, a column for each
language: all of them, or those named (`just mac translation check de fr`).
Marks with ✗ what is missing, left over or has other placeholders than the
English text, and says last of each language whether it is complete. The texts
are in the order of the source; `--asc` or `--desc` sorts them by the English
text.

`just mac translation new fr`

: Starts a language: `Resources/fr.lproj` with every text of the source, in
English, to be translated.

`just mac build`

: Only builds `GPeeks.app` (`Tools/build.sh`).

`just mac quicklook file.gpx`

: Builds `GPeeks.app`, registers its Quick Look extension with macOS and shows
the preview of the file, as the Finder does at the space bar. macOS uses one
copy of the extension, so previews in the Finder come from this build until
another copy of GPeeks is registered. Copies that are gone from disk, such as
the build of a removed worktree, are taken out of the LaunchServices database
first and named: while one is listed, Quick Look shows the plain preview. A
Finder that still shows the plain preview afterwards needs `killall Finder`.

`just gpx open <name>`

: Opens a copy of a fixture by part of its name. Use `just gpx list` to see the
available files.

`just mac benchmark calculations`

: Measures climbs and daylight on the UI actor in the isolated release test app,
using a temporary generated plan; stops the app afterwards.

`just mac benchmark file file.gpx`

: Measures GPX reading, writing and height replacement in a release build,
without changing the input.

`just gpx stats file.gpx`

: What the parser makes of a file, without a window.

`just gpx validate file.gpx`

: Checks the GPeeks elements of a file against the schemas in
`Documentation/schemas` and names each that does not fit.

`just mac test [args...]`

: The tests; arguments go to `swift test`, as in
`just mac test --filter MapUpdate`.

`just mac coverage [report|html]`

: Runs the tests and prints how much of each source file they ran; with `html`,
writes a page with every line marked and opens it.

`just mac build test`

: Builds `GPeeksTest.app`, the build a test can drive.

`just mac ui <command...>`

: Drives `GPeeksTest.app` (`Tools/uitest`). Use `just mac ui help` to list the
commands of the running test app.

`just mac screenshot-window [scene]`

: Opens the English test app for a manual screenshot. The default `map` scene
shows Iceland at 1160 × 770 points. Use `just mac screenshot-window climbs` for
another scene. Close it with `just mac ui stop`.

`just mac screenshots [scenes...]`

: Takes the pictures of GPeeks that `Screenshots/scenes.txt` describes, in
English and with numbers and dates as its region writes them, into
`Screenshots/en` (`Tools/screenshots`). Each is taken in `GPeeksTest.app`,
started anew, and from the screen; `just mac ui scene` prints a scene for what
was set up by hand in the app: the app comes to the front and takes the keyboard
meanwhile.

`just companion`

: Lists Companion commands and arguments. `just companion run` starts the phone
preview. See [Run Companion](Companion/README.md#run-companion).

`just companion screenshots [se|pro|pro-max] [words...]`

: Takes pictures of Companion's screens on an iPhone Pro or the device named,
all or those with a word in their name, into `Companion/screenshots` and opens a
page with all of them (`Tools/companion-screenshots.mjs`). Not in git.

`just website start`, `just website build`, `just website preview`

: Serves the website in `Website` for working on it; builds it into
`Website/dist`; builds it and serves what was built.

`just website deploy`, `just companion deploy`

: Triggers a deploy of `main` at Cloudflare, with the deploy hook in
`CLOUDFLARE_DEPLOY_HOOK` of `Website/.env.local` or `Companion/.env.local`.

`just mac smoke`

: Opens every fixture in `GPeeksTest.app`: it must still answer after each.

`just mac format`, `just mac lint`

: `swift format` by the rules in `.swift-format`, and what the formatter cannot
fix.

`just repo format-docs`, `just companion format`, `just website format`

: Run Oxfmt on Markdown, Companion code or website code. The hooks use the same
settings.

`just repo hooks`

: Every pre-commit hook, over all files.

`just repo compare-docs <article>`

: Writes a page with the article as committed beside the working copy, section
by section, and prints its path (`Tools/Reviews/docs-compare.mjs`). `--out`
names the folder for the page; without it the page goes to the temporary
directory of the system. `--report` and `--review` add what a rewrite and its
review left behind.

`just repo review-docs <article...>`

: Opens Claude Code with the prompt `Tools/Reviews/docs-review-and-rewrite.md`
and these articles: a review and a rewrite of each, and a page that compares the
old text with the new. `--out` names the folder for the pages.

`just repo summarise-docs <article...>`

: Opens Claude Code with the prompt `Tools/Reviews/docs-summarise.md` and these
articles, which gives each a summary in the frontmatter of its file. An article
that has a summary keeps it unless `--replace` is given.

`just repo test reviews`

: Tests the two commands that start a run and the tool that writes the
frontmatter, on articles in a temporary folder (`Tests/test_reviews.py`).

`just repo upgrade`

: Raises every version the repository names (`Tools/upgrade.py`): the packages
in `Website/package.json` and `Companion/package.json`, which it also installs,
the hooks in `.pre-commit-config.yaml` with their Oxfmt, and the versions that
the tools and workflows name: the major version of a package of `uv` or npm, and
the tag of an action. That is the major tag such as `v7`, or the exact one such
as `v10.4.2` for an action that publishes no major tag. The report lists each
version before and after, the packages that are held back with the reason
(`HELD` in the tool) and what `npm audit` finds. Nothing is committed: run
`just test` and commit what holds.

`just repo test upgrade`

: Tests the upgrade on a temporary folder, with npm, pre-commit and the network
faked (`Tests/test_upgrade.py`).

`just mac check`

: Format, lint, tests and smoke: before a commit that is more than a line.

`just gpx generate`, `just gpx reset`

: Writes the fixtures anew from `Fixtures/make.py`; brings them back as they are
in git.

`just gpx large`

: Writes `Fixtures/large/monster.gpx`, a route of 3,262 km for trying a large
file by hand; not in git, not tested.

`Justfile.local`

: Not a recipe but a file for recipes of one's own. The `Justfile` imports it
when it is there, and git ignores it.

`just repo worktree <name>`

: Creates `.worktrees/<name>` on the branch `<name>`, new from `main` or the one
there is, copies the ignored files listed in `.worktreeinclude` and installs the
npm packages. `git worktree remove .worktrees/<name>` removes it; the branch
stays.

`just repo clean`

: Removes what the builds made.

`just release publish 1.0`

: Makes the release 1.0 of `main`: the release commit, every test, the build and
its notarization on this Mac, then the question whether to publish it. See
[Releasing](#releasing).

`just release preview`

: The same for `main` as it is, published as a pre-release named after the day.

`just release dry-run`

: The tests and the build of the commit that is checked out; publishes nothing
and leaves `GPeeks.dmg` in the root of the repository.

`just release notes 1.0`

: Prints the page of the release 1.0: how to install GPeeks and the section
`[1.0]` of the changelog, after checking that `Info.plist` has that version.

`just release build`

: Builds `GPeeks.app` as it is published: both architectures, the number of
commits as build number, the Developer ID and the hardened runtime.

`just release dmg`

: Packs that build into `GPeeks.dmg`, beside a link to the Applications folder,
with the window of `Shared/Mac/dmg`, and signs the disk image.

`just release dmg window`

: Makes `Shared/Mac/dmg` anew, after the picture or the layout of that window
changed: draws the picture and has the Finder arrange the window of a throwaway
image, which shows on the screen for a moment.

`just release notarize GPeeks.app`

: Has Apple notarize the app or `GPeeks.dmg` and staples the ticket to it.

The build should not print concurrency warnings from `ViewerModel.swift`.

## Trying a real file without a window

The binary has command line modes that print what it worked out and open no
window. They are for trying a real file, and for what needs the network or the
map data on disk, which the tests do not use. They are at the end of
`Sources/GPeeks/main.swift`, each with a comment.

**Mode**

: **What it prints**

`--stats file.gpx`

: Length, ascent, climbs, descents, waypoints, moving time; with the surface,
where it was found before.

`--surface file.gpx`

: Downloads the map data if it is missing, reads the surface and prints the
share of each kind.

`--supply file.gpx`

: The places of supply found in the map data on disk, and the opening hours that
could not be read.

`--hours "Mo-Fr 08:00-18:00"`

: How GPeeks reads opening hours: a week, half hour by half hour.

`--poi-test in.gpx out.gpx`

: Adds one waypoint of every kind: a file for trying what a GPS device makes of
them.

`--edit-test in.gpx out.gpx`

: Changes the first waypoint as the editor would, writes, reads back and
compares.

`--settings-test in.gpx out.gpx`

: Writes fixed settings into the file, reads back and compares.

`--elevation-test in.gpx out.gpx`

: Fetches heights for the file and writes them into a copy.

They are called as `GPeeks.app/Contents/MacOS/GPeeks --stats file.gpx`.

`--mcp` is no such mode: it is what an assistant starts to reach the running
app, and prints nothing for a person. See
[GPeeks and an AI assistant: the MCP server](Documentation/mcp-server.md).

## Measuring route calculations

`just mac benchmark calculations` generates a temporary stress plan with 20,001
points and 1,000 planned stops, opens it in `GPeeksTest.app`, and reports median
times from seven recalculations of climbs and daylight on the main actor. It
then stops the test app and removes the plan. The user's GPeeks settings and
files are not changed. The `timings` command is only compiled into the test app.

This measures the calculation methods, including model updates, rather than
total UI latency or frame rendering. Compare the same input and build
configuration before and after a change; the stress plan is not a typical route
and the timings are not test thresholds. Its gentle gradients primarily stress
daylight and planned stops; use a route with qualifying climbs and repeated laps
to measure repeat matching. For another file, use `just mac ui start file.gpx`,
`just mac ui timings`, then `just mac ui stop` after building the test app.

The file benchmark also reports `write_heights`, a separate temporary write
replacing each point's height with its existing value (or zero when missing).
This measures the height-writing path without changing the input file; it is not
a measurement of terrain downloads.
