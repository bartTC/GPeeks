# GPeeks for Mac

Follow the [repository instructions](../../AGENTS.md) as well. Paths below are
relative to the repository root.

## Commands

```sh
just mac run                 # builds and signs GPeeks.app in the repo root, quits the running one and
                             # opens the new one with the file opened last; `just mac run file.gpx` with that file
just mac run-language en     # the same, with the app in that language
just mac build               # only builds GPeeks.app (Tools/build.sh)
just mac quicklook file.gpx  # builds GPeeks.app, registers its Quick Look extension and shows the preview of the file
just mac build test          # builds GPeeksTest.app instead, with the code under #if TESTHOOKS
just mac ui start file.gpx   # starts GPeeksTest.app in the background, to drive and look at (Tools/uitest)
just mac smoke               # opens every fixture in GPeeksTest.app
just mac test                # the tests in Tests/GPeeksTests; they also run at each commit
just mac coverage            # the tests, and how much of each source file they ran; `just mac coverage html` marks every line
just mac format              # format, by the rules in .swift-format
just mac lint                # what the formatter cannot fix
just mac check               # format, lint, tests and every fixture in the app
just gpx open <name>         # opens a copy of a fixture in GPeeks.app
just gpx large               # writes Fixtures/large/monster.gpx, 3,262 km, for trying a large file by hand
just mac translation check   # every text beside its translations, all languages or `de fr`
just mac translation new fr  # starts a language: every text of the source, in English, to translate
just mac screenshots         # takes the pictures Screenshots/scenes.txt describes, in English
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
- After an app change, run `just mac run` before committing. It builds, quits
  the running app and opens the new one with the file that was open.
- The build should not print concurrency warnings from `ViewerModel.swift`.
- `/housekeeping` (`.claude/skills/housekeeping`) is the clean-up pass over the
  code.
- `/screenshots` (`.claude/skills/screenshots`) is how the pictures of the app
  are taken: a new route, a new scene arranged with the user, and the pictures
  themselves.

## Architecture

All the code is in `Sources/GPeeks`, one flat folder.
`Documentation/architecture.md` describes the components and lists the files.
Explain technical choices beside the code. Keep `Documentation/decisions.md` for
choices that matter to people using the apps.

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
  a user drags in (see the comment on `WindowToolbar`). An item is a case of
  `WindowToolbar.Item`; no item is held in its place, and both kinds of space
  are allowed. `ToolbarTests` holds that.
- **Two places for settings.** Those of the app are in UserDefaults
  (`SettingsView`). Those of one route (start time, day and night, the sport,
  rider and bike or a speed on foot, and the GPS device it is written for) are
  `FileSettings` and are saved in the GPX file itself.
- **Reading and writing GPX.** `GPXLoader` (`GPX.swift`) reads with `XMLParser`
  and keeps only what GPeeks uses; it then works out distances, stretches and
  climbs. `GPXWriter` (`GPXWriter.swift`) builds no document: it takes the text
  of the file on disk and replaces only the `<wpt>` elements and GPeeks' own
  elements (`gpeeks:waypoint`, `gpeeks:settings`, `gpeeks:hidden`,
  `gpeeks:notes`, `gpeeks:title`, `gpeeks:surface` with its `gpeeks:span`
  children, namespace `urn:gpeeks:gpx:1`), so that what other programs wrote
  stays. Keep the reader and writer requirements in `GPXCompatibility.swift` and
  the stable namespace `urn:gpeeks:compatibility:1` in sync with Companion and
  the skill. Of the track it changes only its direction, the heights and the
  name, each only when the user asked for it.
  `Documentation/reading-and-writing-gpx.md` has the whole of it. The format
  itself (every element and attribute, what is in the file and what is not, and
  the rules for every reader and writer) is in `Documentation/file-format.md`,
  which holds for Companion and the skill too, and again in
  `Contrib/Skills/gpeeks`, a skill for users with two Python scripts that write
  it: a change to the format is a change in both.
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
  from another program. A `DeviceProfile` (`DeviceProfiles.swift`) is everything
  about one device: the types it takes, where cut-offs and stops go, and notices
  about what the device or its service was seen to do
  (`Documentation/hammerhead-karoo.md`). The profile is a setting of the route.
  `DeviceTable` is the Export for Device window: `DeviceRow`
  (`DeviceRows.swift`) works out what is written from the same code that writes
  the file, so the two cannot disagree. For a Garmin Edge the export adds a FIT
  course (`FITCourse.swift`), which Garmin Connect imports with stops and
  cut-offs; `Documentation/fit-course.md` lists its messages and fields.
- **App text.** SwiftUI localises text in views automatically. Pass other
  user-facing strings through `L("…")`. A new text needs its line in every
  translation.

The calculation references in `Documentation/` are `distance-and-climbs.md`,
`time-estimate.md`, `times-and-daylight.md`, `elevation-data.md`, `surface.md`
and `supply.md` (including opening hours). Update `data-on-disk.md` when what is
stored or sent from the Mac changes.

### Localisation

Only the app is localised. Keep German and all other translations exclusively in
`Resources/<language>.lproj/Localizable.strings` and
`Resources/<language>.lproj/InfoPlist.strings`. Keep the source strings in
English. Use English examples even when documenting how to translate the app.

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

## Tests

The tests are in `Tests/GPeeksTests`, written with Swift Testing
(`import Testing`, not XCTest, which needs full Xcode). They open no window, use
no network and read none of the app's settings.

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
- Each Mac issue in `Documentation/known-issues.md`, including those shared with
  Companion, belongs in `KnownIssuesTests.swift` as a test of how it should be,
  inside `withKnownIssue`. Such a test fails once the issue is fixed: then it
  moves to the suite it belongs to and the issue leaves the list.

Keep the
[surface tables](../../Documentation/surface.md#surface-data-in-an-open-plan)
and [SavedSurfaceTests](../../Tests/GPeeksTests/SavedSurfaceTests.swift) in
sync. Each “Situation” has one scenario with the same label. Run
`just mac test --filter SavedSurfaceTests` for the names and behaviour and
`just gpx parity` for the recalculated hiking plan in WebKit.

### Trying it in the app

What only shows in a window (layout, what a click does, what the map draws after
a swipe) is tried in `GPeeksTest.app`, not in the user's GPeeks and not with the
mouse:

```sh
just mac build test && just mac ui start file.gpx
just mac ui map pan 0.5 0    # or: map zoom 0.5, drag, scroll, click, zoom, waypoint add …
just mac ui state                   # what the model and the map hold, as JSON
just mac ui shot out.png            # a picture of its window
just mac ui stop
```

- `just mac ui commands` lists the commands; they are in `TestHooks.swift`. A
  check that needs something the app cannot be told or asked yet gets a new
  command there.
- The test app is another app to the system (`app.gpeeks.GPeeks.test`): it has
  settings of its own, which every start resets, it stays in the background, and
  its mouse events go into its own queue. It is started unattended and asks no
  question (unsaved changes, a file changed by another program): nobody would
  answer, and every command after it would wait. Never send clicks, keys or
  scrolls to the screen (System Events, CGEvent posted to the system): they land
  in whatever the user is working in.
- `just mac screenshots` is the one exception: its pictures are taken from the
  screen, so that they show the colours of an active app and the glass of a
  popover, and for that the test app comes to the front (`just mac ui activate`,
  `just mac ui screen out.png`). Only when pictures are asked for.
- Stop it when the check is done. Do not leave it open for the user to find.
- MapKit draws neither map nor track while a window is wholly covered; `state`
  says whether the window is visible. A picture of a covered window proves
  nothing about the map.
- After changing the app, follow the
  [build and relaunch instructions](#commands).
