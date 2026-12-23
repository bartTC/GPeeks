# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with
code in this repository.

GPeeks is a macOS app (macOS 14 and later) for looking at GPX routes of
long-distance and multi-day adventures, by bike or on foot: map, elevation
profile, climbs, waypoints, a time estimate, the surface and places of supply
from OpenStreetMap. It is published, from version 1.0 on: the file format and
the settings are fixed. A change to either has to keep reading what a released
version wrote, and needs a release, whose changelog names it.

## Language

Write everything in this repository in English, regardless of the language of
the conversation. This includes source code, comments, filenames, app text, the
website and its local style guide, documentation, tools, downloads, tests,
fixtures, example routes and text in screenshots. Use English for commit
messages and GitHub content too. Preserve proper names, original source credits
and verbatim transcripts such as the Zugspitze demo.

Write design notes, mockup text and concept documents such as `CONCEPT.md` in
English too. Translate German drafts before adding them to the repository.

Only the app is localised. Keep German and all other translations exclusively in
`Resources/<language>.lproj/Localizable.strings` and
`Resources/<language>.lproj/InfoPlist.strings`. Keep the source strings in
English. Use English examples even when documenting how to translate the app.

## Commands

Everything is run with `just`, the one way in: `just` alone lists the recipes of
the `Justfile`. A helper that is needed again and again becomes a recipe there,
and is not called by its path.

```sh
just run                # builds and signs GPeeks.app in the repo root, quits the running one and
                        # opens the new one with the file opened last; `just run file.gpx` with that file
just run-language en    # the same, with the app in that language
just build              # only builds GPeeks.app (Tools/build.sh)
just test-app           # builds GPeeksTest.app instead, with the code under #if TESTHOOKS
just ui start file.gpx  # starts GPeeksTest.app in the background, to drive and look at (Tools/uitest)
just smoke              # opens every fixture in GPeeksTest.app
just test               # the tests in Tests/GPeeksTests; they also run at each commit
just coverage           # the tests, and how much of each source file they ran; `just coverage html` marks every line
just format             # format, by the rules in .swift-format
just format-companion   # format the Companion's code, by the rules in .oxfmtrc.json
just lint               # what the formatter cannot fix
just hooks              # every pre-commit hook; they also run at each commit
just check              # format, lint, tests and every fixture in the app
just fixture <name>     # opens a copy of a fixture in GPeeks.app
just fixture-large      # writes Fixtures/large/monster.gpx, 3,262 km, for trying a large file by hand
just skill-zip          # packs Contrib/Skills/gpeeks.zip anew, after every change to the skill
just translation-check     # every text beside its translations, all languages or `de fr`
just translation-new fr    # starts a language: every text of the source, in English, to translate
just screenshots        # takes the pictures Screenshots/scenes.txt describes, in English
just companion [ngrok] [sim] # watch and serve locally, optionally through ngrok or with simulated GPS
just companion-build [sim]   # build Companion/dist or Companion/dist-demo
just companion-test          # all Companion tests, or add fast, browser, parity, setup or watch
just site-start         # serves the website in Website (Astro) for working on it
just site-status        # says whether the website is being served, without starting it
just site-logs          # what a server in the background has logged; one from site-start logs into its terminal
just site-stop          # stops its server, when it runs in the background
just site-build         # builds the website into Website/dist
just site-preview       # builds it and serves what was built
just site-icons         # exports the app icon for an iOS home screen, after the icon changed
just release 1.0        # Unreleased in CHANGELOG.md becomes 1.0, Info.plist gets 1.0, committed and
                        # tagged v1.0; asks, then pushes, and GitHub builds, notarizes and publishes it
```

- A Swift package with one executable target, one test target and no
  dependencies; it builds and tests with the command line tools alone. There is
  no Xcode project.
- Besides the tests, the binary has command line modes that print what it worked
  out and open no window, for trying a real file and for what needs the network
  or the map data on disk: `GPeeks.app/Contents/MacOS/GPeeks --stats file.gpx`,
  and `--surface`, `--supply`, `--hours "<opening_hours>"`, `--poi-test`,
  `--edit-test`, `--settings-test`, `--elevation-test` (the last four take
  `in.gpx out.gpx`). They are at the end of `Sources/GPeeks/main.swift`, each
  with a comment that says what it does.
- After a change, `just run`: it builds, quits the running app and opens the new
  one with the file that was open.
- The build should not print concurrency warnings from `ViewerModel.swift`.
- `/housekeeping` (`.claude/skills/housekeeping`) is the clean-up pass over the
  code.
- `/screenshots` (`.claude/skills/screenshots`) is how the pictures of the app
  are taken: a new route, a new scene arranged with the user, and the pictures
  themselves.
- The website is an Astro site in `Website`, with its `package.json` and
  everything of Node in that folder and nothing of it in the root. It renders
  the files of `Documentation/` where they are
  (`Website/src/content.config.ts`); the title of a document is its first
  heading.

## Architecture

All the code is in `Sources/GPeeks`, one flat folder.
`Documentation/architecture.md` has the whole of it for people, with a table of
the files; `Documentation/decisions.md` has the reasons. What follows is what to
keep to.

- **One model for each window.** `ViewerModel` (`@MainActor`,
  `ObservableObject`) holds the open file, the track, the waypoints, undo, and
  everything loaded for them. `WindowRoot` in `main.swift` makes it and hands it
  down as an environment object; the menus act on `ViewerModel.front`. Views do
  no work of their own: they read the model and call it.
- **No `@State`.** It is a macro whose compiler plugin comes only with full
  Xcode. State of a view is in `ViewerModel` or in `@AppStorage`. A UserDefaults
  key is a `static let …Key` on the type the setting belongs to, used by
  `@AppStorage` and `UserDefaults` alike.
- **The toolbar is AppKit's.** `WindowToolbar` (`Toolbar.swift`) is the delegate
  of an `NSToolbar`; SwiftUI's `.toolbar` is not used, since it drops the spaces
  a user drags in (`Documentation/decisions.md`). An item is a case of
  `WindowToolbar.Item`; no item is held in its place, and both kinds of space
  are allowed. `ToolbarTests` holds that.
- **Two places for settings.** Those of the app are in UserDefaults
  (`SettingsView`). Those of one route (start time, day and night, the sport,
  and rider and bike or a speed on foot) are `FileSettings` and are saved in the
  GPX file itself.
- **Reading and writing GPX.** `GPXLoader` (`GPX.swift`) reads with `XMLParser`
  and keeps only what GPeeks uses; it then works out distances, stretches and
  climbs. `GPXWriter` (`Waypoints.swift`) builds no document: it takes the text
  of the file on disk and replaces only the `<wpt>` elements and GPeeks' own
  elements (`gpeeks:waypoint`, `gpeeks:settings`, `gpeeks:hidden`,
  `gpeeks:notes`, namespace `urn:gpeeks:gpx:1`), so that what other programs
  wrote stays. Of the track it changes only its direction, the heights and the
  name, each only when the user asked for it.
  `Documentation/reading-and-writing-gpx.md` has the whole of it. The format
  itself (every element and attribute, what is in the file and what is not) is
  in `Documentation/file-format.md`, and again in `Contrib/Skills/gpeeks`, a
  skill for users with two Python scripts that write it: a change to the format
  is a change in both.
- **The time estimate.** A route has a sport (`Sport`: cycling, hiking,
  running), which says which model gives the speed. Every number it assumes is
  in `RideModel.swift` (`RideModel` for a bike, `FootModel` on foot), explained
  in `Documentation/time-estimate.md` and repeated in
  `Contrib/Skills/gpeeks/set_settings.py`. Change all three together.
- **OpenStreetMap data stays on the Mac.** `OSMData.swift` downloads the
  Geofabrik extracts a track runs through and reads the PBF format with a parser
  of its own. `SurfaceLoader` and `SupplyLoader` both read from these files; the
  track is never sent anywhere.
- **An assistant reaches the running app.** GPeeks is a server of the Model
  Context Protocol: an assistant starts `GPeeks --mcp` (`MCPServer`), which
  hands each call of a tool to the running app over a socket. A tool
  (`MCPTools`) is one more caller of `ViewerModel`, as a view is, and answers
  with the rows of `RouteInfo`; it does no work of its own beside the model and
  saves no route. Two reach past the model: `take_picture` writes a picture
  among the temporary files, and `set_display` sets the switches of the display
  panel and the kind of map, the only settings of the app a tool sets.
  `AgentSetup` makes what connects an assistant (Settings › AI Integration).
  `Documentation/mcp-server.md` has every tool: a new tool or argument is a
  change there, and in `MCPToolsTests`. A prompt (`MCPPrompts`) is a text the
  user picks in the assistant, such as the one for a report: it names tools to
  read and holds no data of a route, so nothing is given twice.
- **Addresses of other servers** (map tiles, Geofabrik, terrain tiles, Google
  Maps) and the User-Agent are in `Services.swift` and nowhere else;
  `Documentation/external-services.md` says what each service is and under which
  terms it may be used. GPeeks is to be released as open source, so these terms
  are something a release has to meet: a new or changed service gets its credit
  in `Credits` (About GPeeks) and its terms in that document.
- **The map** is an `MKMapView` wrapped by `TrackMapView` (`MapView.swift`),
  with its own tile overlay and a tile cache on disk. `updateNSView` compares
  what is on the map with what should be and changes only the difference: see
  the rule below.
- **Waypoints for a device.** `WaypointMapping` guesses the kind of a waypoint
  from another program; `DeviceTable` and `Documentation/karoo-poi-types.md` say
  what a Hammerhead Karoo makes of each kind, found by trying.
- **App text.** SwiftUI localises text in views automatically. Pass other
  user-facing strings through `L("…")`. A new text needs its line in every
  translation.
- **How a number comes about** is written down, one document for each:
  `distance-and-climbs.md`, `time-estimate.md`, `times-and-daylight.md`,
  `elevation-data.md`, `surface.md`, `supply.md` (with the opening hours). A
  change to a threshold, a list of tags or a rule there is a change to its
  document. What is kept on disk and what leaves the Mac is in
  `data-on-disk.md`; the words for things are in `glossary.md`. `README.md`
  lists every document, `CONTRIBUTING.md` has the table of what a change brings
  with it.
- The files under `Documentation/` are in English.
  `Documentation/known-issues.md` lists what GPeeks is known to get wrong; an
  issue leaves the list when it is fixed. Open work is in GitHub issues; there
  is no `TODO.md`.

## Writing documentation

The public articles in `Documentation/` are a technical reference for GPeeks and
Companion. Write in plain English. A reader who knows the route should be able
to work out how the app arrived at a result without reading the source. Use
[Surface](Documentation/surface.md),
[Time estimate](Documentation/time-estimate.md) and
[Speed and moving time](Documentation/companion-speed.md) as models.

- Name articles and sections after the data, calculation or behaviour they
  explain. “How Companion handles GPX files” covers which points count, which
  settings the file supplies and what can be calculated when data is missing.
  Avoid task headings such as “Open a ride” and first-person FAQ questions.
- Omit onboarding, step-by-step instructions, support FAQs and troubleshooting
  checklists. Describe a setting by its effect on the result. For a known
  limitation, give the conditions that trigger it and the observable
  consequence.
- Start with what the result means and what it affects. Then follow the data
  from its source through the calculation to the result. Give the reason for a
  rule where it helps explain the outcome.
- For an external service or device integration, state what triggers a request,
  what data crosses the boundary, what the app can verify and what happens when
  the service is unavailable.
- Use the words in the [glossary](Documentation/glossary.md) and the labels in
  the app. Explain a technical term when it first occurs.
- Give the units, defaults and exact thresholds. Say what happens at the
  boundary. For example, with a waypoint radius of 100 m, a rider who has
  reached the waypoint is still there at 150 m. On a straight road the next leg
  has begun at 151 m past it.
- Use a worked example with numbers the reader can check. A short formula, table
  or diagram can make a rule easier to follow. Explain what each quantity or
  mark means.
- Distinguish measurements, estimates and assumptions. Say where the result can
  be wrong and what the app does with missing or ambiguous data. Check the rules
  and examples against the implementation. Keep source names in a short code
  reference where useful.

## Interface

- **No grey text on the map.** Labels, units and legends on the map, and on the
  material panels over it, have the full text colour, not `.secondary`: grey on
  grey cannot be read. In an ordinary window, such as the side list, grey is
  fine.
- **No explaining text in a view.** GPeeks is an app, not its documentation: a
  view shows data, with short labels and column titles. What a view is for,
  where its data comes from, when something was last tried and why it is so
  belongs in `Documentation/`, or in a tooltip at most. A short text that tells
  the athlete what something means for them, or what to do where a view is still
  empty, is fine.

## Tests

The tests are in `Tests/GPeeksTests`, written with Swift Testing
(`import Testing`, not XCTest, which needs full Xcode). They open no window, use
no network and read none of the app's settings.

- **Every bug gets a test.** Before fixing a bug, write a test that fails
  because of it, see it fail, then fix the bug; the test stays. A fix without a
  test is not done. Where a bug cannot be reached by a test yet, say so plainly
  instead of leaving the test out silently, and say what would have to change
  for it to be reachable.
- A new piece of logic (reading, writing, working something out) gets its tests
  with it.
- **Say which tests.** The report of a fix or a change names the tests written
  for it, says whether they were seen to fail first, and says what was only
  tried by hand and has no test. The user is not to have to ask.
- `ViewerModel` is tested without a window (`ViewerModelTests`): what a view
  would call is called, and what it would read is checked. The settings such a
  test depends on are pinned in `TestDefaults`, so that a run does not depend on
  the one before. One of them is `unattended`: with it the model asks no
  question (unsaved changes, a file changed by another program), so that no test
  waits at a dialog nobody answers.
- The files for the tests are made up, so that every number a test expects can
  be worked out from their description: in `Fixture.swift` what a single test
  needs, in `Fixtures/` the archive. Tests must run without local screenshot
  routes. Open a temporary copy whenever the app could save changes.
- `Fixtures/` holds GPX files of every kind GPeeks has met or may meet: tracks,
  waypoints, ways a file is written, broken files. They are for trying things by
  hand as much as for the tests, and `Fixtures/README.md` says what each is and
  what to look at. `Fixtures/make.py` writes the files and the list.
  `FixtureFilesTests` opens every one, all the way to the map.
  `Companion/tests/app/gpx.test.ts` reads the same files in WebKit. For a new
  case, add it to `make.py`, run it and record the expected import result by
  hand in `Tests/GPXFixtures.json` for both suites.
- A test says what must be so, worked out by hand; it does not copy what the
  code gives today.
- What `Documentation/known-issues.md` lists is in `KnownIssuesTests.swift` as a
  test of how it should be, inside `withKnownIssue`. Such a test fails once the
  issue is fixed: then it moves to the suite it belongs to and the issue leaves
  the list.

### Trying it in the app

What only shows in a window (layout, what a click does, what the map draws after
a swipe) is tried in `GPeeksTest.app`, not in the user's GPeeks and not with the
mouse:

```sh
just test-app && just ui start file.gpx
just ui map pan 0.5 0           # or: map zoom 0.5, drag, scroll, click, zoom, waypoint add …
just ui state                   # what the model and the map hold, as JSON
just ui shot out.png            # a picture of its window
just ui stop
```

- `just ui help` lists the commands; they are in `TestHooks.swift`. A check that
  needs something the app cannot be told or asked yet gets a new command there.
- The test app is another app to the system (`app.gpeeks.GPeeks.test`): it has
  settings of its own, which every start resets, it stays in the background, and
  its mouse events go into its own queue. It is started unattended and asks no
  question (unsaved changes, a file changed by another program): nobody would
  answer, and every command after it would wait. Never send clicks, keys or
  scrolls to the screen (System Events, CGEvent posted to the system): they land
  in whatever the user is working in.
- `just screenshots` is the one exception: its pictures are taken from the
  screen, so that they show the colours of an active app and the glass of a
  popover, and for that the test app comes to the front (`just ui activate`,
  `just ui screen out.png`). Only when pictures are asked for.
- Stop it when the check is done. Do not leave it open for the user to find.
- MapKit draws neither map nor track while a window is wholly covered; `state`
  says whether the window is visible. A picture of a covered window proves
  nothing about the map.
- The user's own GPeeks is still quit and opened again after each build, as
  above.

## Git

Commit every change, including work in `Website`, as soon as the relevant checks
pass. For app changes, build and relaunch the app first. For website changes,
run `just site-build`. Make one commit per change the user asked for. Do not
collect changes or wait to be asked.

If a change turns out wrong or the user does not want it, either amend the
commit (a correction to what was just committed) or revert it (the change is to
go). Do not leave uncommitted work in the tree.

**A commit message is a title and a description.** The title is one short line,
70 characters at most, that says what is so now, in the words of somebody who
uses the app. After an empty line comes the description, which may be as long as
it takes:

- what changed, and above all why it was done;
- what was thought about on the way: the other ways that were looked at, and
  what was decided not to do and for what reason, so that nobody has to guess
  later or tries it again;
- the tests, and what was only tried by hand.

The log has commits that are one line of many hundreds of characters. They are
no model: do not take the shape of a message from the commits before it.

**Issues, pull requests and comments on GitHub are shown first.** Write out the
title and the whole text in the conversation and create nothing until the user
has read it and said yes, even when they asked for it. A change they ask for is
shown again before it goes up.

## GitHub Actions

The user starts every run. Do not start or rerun one (`gh run rerun`,
`gh workflow run`), and do not wait for one to end: no `gh run watch`, no
`gh pr checks --watch`, no script that asks again and again. While a script
waits, the user cannot talk to the session.

When a run has failed, read its log once, say what failed and give the exact
step to take. After a push, say what was pushed and end the turn; look at the
result of its runs only when asked.

## Website development server

The user starts the website with `just site-start` in their own terminal. Do not
start, stop or restart it, or start an Astro server in the background
(`astro dev --background`, `astro preview`). Check whether it is running with
`just site-status`. Ask the user for logs from their terminal if needed. To view
a page, use the running server. If it is stopped, ask the user to start it.

## Map: never redraw what has not changed

Whenever something on the map changes (annotations, labels, flags, overlays, the
track's lines), take off only what has gone and put on only what is new. Do not
write `removeAnnotations(all)` followed by `addAnnotations(all)`, nor the same
for overlays: everything on the map flickers once, and the user sees it at every
click. This mistake has been made and reported many times.

- Keep the existing objects by an id, compare each with its new value, and reuse
  the ones that are equal (see the supply flags in `TrackMapView.updateNSView`).
- Where only the look of one changes, draw that view's image again; do not
  replace the annotation.
- Check this before building any change that touches `updateNSView` or adds a
  new kind of thing to the map, and for every setting that changes what the map
  shows.
- `MapUpdateTests` holds the rule: it brings a map in no window up to date and
  looks at which annotations and overlays were replaced. A new kind of thing on
  the map, and a new setting that changes what the map shows, gets its test
  there.
