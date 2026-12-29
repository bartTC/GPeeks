---
summary: >-
  How the Mac app is built: how a GPX file becomes a window, where settings
  live, and how changes are saved back to the file.
---

# Architecture

The Mac app shares a route model between the window, the file on disk and the
tools available to an assistant. [Decisions](decisions.md) explains the choices
that affect planning and following a route.

GPeeks is a Swift package with one executable target (`Sources/GPeeks`, one flat
folder), one test target and no dependencies. The interface is SwiftUI, with
AppKit where SwiftUI does not reach: the map, the toolbar, some text fields,
popovers, the windows.

Start with the file-to-window flow to follow a feature. Changes to behaviour
belong in the window’s `ViewerModel`; views read it and call it. Route settings
travel in the GPX file, app preferences stay on the Mac, and map updates reuse
unchanged objects. The list of source files at the end helps locate each
implementation.

## From a file to the window

1. **Opening.** A file comes from the open panel, the list of recent files, a
   drop or the Finder (`ViewerModel.openInBackground`,
   `ViewerModel.openFromOutside`). A file that is open in another window brings
   that window to the front.
2. **Reading.** `DocumentReader` runs file access and parsing on a worker queue.
   The window accepts a result only for the request that is current. If edits
   were made while the file was read, it asks whether to discard them. A timer
   checks the open file once a second for changes made by another program and
   reads a changed file in the background (see
   [Saving and the file on disk](#saving-and-the-file-on-disk)).
   `GPXLoader.load` (`GPX.swift`) parses the file and returns a `GPXTrack`: the
   points with their distance from the start, the track in stretches of about
   100 m with their gradient, the runs of one gradient band for the map, the
   waypoints with their place along the track, and the settings the file
   carries. Original waypoint XML is also retained, so that hidden waypoints,
   and waypoints that Replace Track transfers to another file, keep their
   foreign fields.
3. **Showing.** `ViewerModel.show` takes the track over and works out what
   follows from it at once: the time estimate (`TimeEstimate`), the climbs and
   descents (`GPXLoader.detectClimbs`), the time zone, and with a start time the
   dark spans (`DarkSpan`: dusk, dawn and night, night from 6° below the
   horizon) and the sun's crossings of the horizon (`SunEvent`).
4. **What takes longer** comes afterwards, each in a task of its own, and only
   where it is wanted: the surface (`SurfaceLoader`), the places of supply
   (`SupplyLoader`), heights for a file that has none (`ElevationLoader`). Each
   task remembers `loadCount`, the count of the open file, as it started. A
   result that arrives after the count has moved on is dropped. File and window
   transitions advance the count and cancel all file tasks, including the
   time-zone lookup. That lookup takes the time zone at the start from a store
   of earlier answers, keyed by the place rounded to the nearest half degree
   (`trackTimeZones`, in UserDefaults). Where the store has no answer, Apple's
   geocoder is asked, which needs the network. Its answer is applied on the
   MainActor and dropped if the count has moved on, also when the newer file
   found its zone in the store.
5. **Changing.** A view calls the model; the model changes waypoints or
   settings, records a step for undo, and marks the file as changed.
6. **Saving.** Automatic saves use an immutable `DocumentSave` request and a
   `DocumentSaveJob` worker. Edits made during a write leave the document
   unsaved (`hasUnsavedChanges`); explicit saving and file/window transitions
   join the worker before changing the document. Explicit saves are synchronous,
   so a discard decision can depend on their result. `GPXWriter.write`
   (`GPXWriter.swift`) takes the text of the file on disk and replaces only what
   GPeeks owns.
   [Opening and saving a GPX file on the Mac](reading-and-writing-gpx.md) covers
   the writer and what it keeps of the file.

## One model for each window

`ViewerModel` (`@MainActor`, `ObservableObject`) holds the open file, the track,
the waypoints, undo, and everything loaded for them. `WindowRoot` in
`main.swift` makes one for each window and hands it down as an environment
object. The menus show what holds for the window in front as SwiftUI reports it,
and act on `ViewerModel.front`.

**Views do no work of their own:** they read the model and call it. That is what
lets `ViewerModelTests` test the app without a window: what a view would call is
called, and what it would read is checked.

What changes many times a second has an object of its own, so that not every
view is drawn again with it: the progress of loading the map data
(`SurfaceProgress`) is watched by its bar alone.

## Two places for settings

- **Those of the app** are in UserDefaults and are set in the settings window
  (`SettingsView`), in the toolbar and in the panels: units, the selected map,
  what is coloured, what counts as a climb, the device the waypoints are written
  for. A key is a `static let …Key` on the type the setting belongs to, used by
  `@AppStorage` and `UserDefaults` alike.
- **Those of one route** are `FileSettings` and are saved in the GPX file
  itself: the start time, day and night, the sport, and what the time estimate
  assumes for that sport (rider and bike, or a speed on foot). A file opens
  again as it was left, on any Mac. A file without settings starts from those
  last used in any file.

How things are drawn is never in the file.

## Saving and the file on disk

- A change sets `hasUnsavedChanges`. With the setting "Save all changes to the
  GPX file immediately" on (off by default), the file is written two seconds
  after the last change, so that keystrokes and a drag are one writing.
- The model looks once a second whether another program has written the open
  file. A newer file is read once it has stayed the same for one more look, so
  that a program that is writing is not caught half way. GPeeks then asks
  whether to reload it. With the setting "Reload the file without asking when
  another program changes it" on (off by default), it reloads without asking,
  unless there are unsaved changes, which a reload would discard.
- The share button of Export for Device hands on the file as saving would write
  it now (`SharedGPX`), not the file on disk.

## The map

The map is an `MKMapView` wrapped by `TrackMapView` (`MapView.swift`). For
OpenStreetMap and CyclOSM it has a tile overlay and a renderer of its own
(`TileRenderer`), which shows a scaled piece of a neighbouring zoom level while
a tile loads, and a cache on disk (`TileCache`).

`updateNSView` is called whenever the model changes. It compares what is on the
map with what should be and changes only the difference:

- The existing objects are kept by an id, each is compared with its new value,
  and those that are equal are reused (see the supply flags in
  `TrackMapView.updateNSView`).
- Where only the look of one changes, that view's image is drawn again; the
  annotation is not replaced.

Removing all annotations with `removeAnnotations(all)` and adding them again
with `addAnnotations(all)`, or the same for overlays, makes the whole map
flicker on every update. So an update replaces only the objects that changed.
`MapUpdateTests` covers this.

When the window, and with it the map, gets larger or smaller, the map shows the
same part of the world as before, as large as it fits (`MapContainer`): a window
made full screen shows the track larger, not more of the land around it. That
part is what the user last moved or zoomed to, or the track fitted in; a change
of size does not count, so the map comes back to it when the size does. MapKit's
own way, which keeps the scale, would show the track small in the middle of a
large window. `MapSizeTests` holds this.

Where the track or a part of it is fitted in, and at a change of size, a map of
tiles keeps to whole zoom levels (`MapContainer.wholeLevels`). A tile server has
pictures of whole levels only, and between two of them the tiles are drawn
larger or smaller than they are, and blurred. The map takes the nearest coarser
level that shows all of the part. That level may show up to twice as much as the
part in each direction, four times the area. A zoom by hand stays where the user
put it. Apple's maps are drawn anew for every scale and need none of this.

The tiles drawn are those that are 256 points wide (`TileSource.level`). On a
screen with two pixels to a point, a pixel of a tile is two by two of the
screen, and the letters of the map are as large as its makers drew them. One
level finer, the tiles would be exact to the pixel and the letters half as
large, too small to read.

GPeeks is always dark, whatever the system is set to (`AppDelegate`).

## The Quick Look preview

`GPeeks.app/Contents/PlugIns/QuickLook.appex` is a Quick Look preview extension
for GPX files (`com.topografix.gpx`), which the Finder shows for a selected file
at the space bar. It shows the map of the window: `QuickLookPreview` reads the
file into a `ViewerModel` and hands that to `TrackMapView`, as `RoutePicture`
does for a picture. The model belongs to no window (`ViewerModel.all` does not
list it), so the same file can be in a preview and in a window at once.

The extension has no code of its own. `Tools/build.sh` puts a copy of the app's
binary into it, and `main.swift` hands over to Foundation's `NSExtensionMain`
where the binary runs inside an `.appex`. `QuickLook.plist` is the `Info.plist`
of the extension and `QuickLook.entitlements` its entitlements. `GPeeksTest.app`
is built without it, so that macOS knows one preview for GPX files.

macOS runs a preview in a sandbox, which decides what it can show:

- **Only the file is readable**, and only for reading. The settings of the app,
  its caches and the map data are out of reach, so a preview can show neither
  the surface nor places of supply.
- **The map shows the line and the waypoints.** Whatever is set in the app, a
  preview uses Apple's map, flat and without the control for tilting it
  (`TrackMapView.relief`), and draws the line in one colour, without climbs and
  without kilometre markers.
- **MapKit and the network need rules of the extension's own.** The sandbox of a
  preview has neither, and ignores the entitlement an ordinary app asks for the
  network with. `QuickLook.entitlements` adds both as sandbox rules through
  `com.apple.security.temporary-exception.sbpl`. Apple documents neither that
  entitlement nor the rules, so a version of macOS that drops them leaves the
  preview with its waypoints and labels on an empty map.
- **The map is filled once it is in a window.** Quick Look asks for the preview
  before its view is in one. With the track put on the map then, MapKit draws
  neither its map nor the track, only the markers, so
  `QuickLookPreviewController` waits for the first layout in a window.
- **A preview changes nothing.** `QuickLookPreview.settings` turns off saving,
  the list of recent files, every question and every lookup in map data, and
  holds what the map shows.

`QuickLookPreviewTests` covers the model, the map and the settings of a preview,
and holds every file in `Fixtures` in a preview beside the same file in a
window. Whether macOS finds the extension and MapKit draws inside the sandbox
shows only in a preview itself: `just mac quicklook file.gpx`.

## OpenStreetMap data stays on the Mac

`OSMData.swift` downloads the Geofabrik extracts of the regions a track runs
through and reads the PBF format with a parser of its own, just enough of it to
get the ways and places near the track. Geofabrik learns which regions are
requested, not the track. `MapDataLoader` handles region lookup, download
consent and downloads for `SurfaceLoader` and `SupplyLoader`, which both read
from these files and both keep what they found for a track in a cache. See
[Surface](surface.md), [Places of supply and opening hours](supply.md) and
[Data on the Mac and on the network](data-on-disk.md).

## Other servers

Every address outside the Mac and the User-Agent are in `Services.swift` and
nowhere else. [External services](external-services.md) says what each service
is and under which terms it may be used. GPeeks is to be released as open
source, so these terms are something a release has to meet: a new or changed
service gets its credit in `Credits` (About GPeeks) and its terms in that
document.

## An assistant reaches the running app

GPeeks is a server of the Model Context Protocol: an assistant starts
`GPeeks --mcp` (`MCPServer`), which holds no route and hands every call of a
tool to the running app over a socket (`LineSocket`, `AgentAccess`). There a
tool (`MCPTools`) is one more caller of `ViewerModel`: it reads what a view
reads and calls what a click calls, so a change by an assistant is a step of
Undo and is saved as any other. The rows it answers with are built in
`RouteInfo.swift`. A prompt (`MCPPrompts`) is a text the user picks in the
assistant, such as `route_report` for a report on a route: it names tools to
read and holds nothing of a route. See
[GPeeks and an AI assistant: the MCP server](mcp-server.md).

## Texts

English is in the source; the translations are in
`Resources/<language>.lproj/Localizable.strings`. See
[Translating](translating.md).

## No `@State`

`@State` is a macro whose compiler plugin comes only with full Xcode, and GPeeks
builds without it. The state of a view is in `ViewerModel` or in `@AppStorage`.
Where a view of AppKit's own has to remember something for the length of a drag,
it does so itself (the edge above the profile in `ContentView.swift`).

## The files

**File**

: **What is in it**

`main.swift`

: The app, its windows and menus, and the command line modes.

`ViewerModel.swift`

: The model of a window: file, track, waypoints, undo, saving, and what is
loaded for them.

`ContentView.swift`

: The window: map, the panels around it.

`Toolbar.swift`

: The toolbar of a window: an `NSToolbar` whose items read the model and call
it.

`Dashboard.swift`

: The window without a file: the recently opened files as cards.

`DocumentReader.swift`, `DocumentSave.swift`

: Background file reads and automatic writes, with immutable save requests.

`MapDataLoader.swift`

: Shared map-region lookup, consent and downloads.

`FileBenchmark.swift`

: Repeatable timings for GPX reading and writing without a window.

`XMLText.swift`

: Original-text XML element boundaries for preserving comments and foreign
content during saves.

`GPX.swift`

: `GPXLoader` and what it returns: track, points, stretches, climbs, waypoints.

`GPXSurface.swift`

: Validates the [track checksum](file-format.md#saved-surface) and surface
spans, maps them to calculation stretches and combines adjacent matches for
saving and sharing.

`GPXCompatibility.swift`

: Checks the minimum reader and writer levels and supplies the declaration on
save.

`Waypoints.swift`

: `WaypointKind`, `FileSettings` and the files the share menu hands on.

`GPXWriter.swift`

: Writes the waypoints and the settings into the GPX file.

`DeviceProfiles.swift`

: The devices a file can be written for, each with all its rules: the types for
the kinds of waypoint in GPX and FIT, where cut-off and stop go, and the
notices.

`DeviceRows.swift`

: What Export for Device says of each waypoint (`DeviceRow`) and the rows of its
Companion preview (`TimelineRow`).

`FITCourse.swift`

: Writes the FIT course that Export for Device adds to the GPX file for a Garmin
Edge: the track as records, the waypoints as course points with their stops and
cut-offs. [The FIT course for a Garmin Edge](fit-course.md) lists its messages
and fields.

`WaypointMapping.swift`

: The words by which the kind of a waypoint from another program is guessed.

`DeviceTable.swift`, `NoteMarkdown.swift`

: The Export for Device window: what is written of each waypoint for the device
of the file, what the device was seen to make of it, and the route as
Companion's timeline shows it, with a native preview of route and waypoint
notes. Foundation parses Markdown for the preview and plain text excerpts. The
Mac and Companion display notes longer than 32,768 UTF-16 code units as plain
text to limit synchronous parsing. The GPX writer keeps the original text.

`RideModel.swift`, `TimeEstimate.swift`

: The numbers of the time estimate (`RideModel` for a bike, `FootModel` on
foot), and the model; also `Sport`, `RideSettings`, `FootSettings` and
`ClimbSettings`.

`Sun.swift`

: Where the sun stands.

`DaylightPlan.swift`, `PlannedStops.swift`

: The dark spans and sun crossings of a route plan, with cumulative planned-stop
times for repeated arrival queries.

`RouteTimes.swift`

: When the athlete is where, for one set of settings: time since the start, time
of day, the reserve before a cut-off, moving time at night. The window has those
of the file's settings; an assistant asks for others.

`Stages.swift`

: The stages, and their table.

`Elevation.swift`

: `ElevationLoader`: heights from terrain tiles.

`OSMData.swift`

: The Geofabrik extracts and the PBF parser.

`Surface.swift`

: `SurfaceKind` and `SurfaceLoader`.

`Supply.swift`

: `SupplyLoader` and the panel.

`RouteInfo.swift`

: What GPeeks works out for a route as rows of JSON: what the tools for an
assistant answer with.

`MCPServer.swift`, `MCPTools.swift`, `MCPPrompts.swift`

: GPeeks as a server of the Model Context Protocol for an assistant: the
protocol and `GPeeks --mcp`, which the assistant starts; the tools, with what
each answers from the routes open in the windows and what it changes there; and
the prompts, the texts a user picks in the assistant.

`AgentSetup.swift`

: How an assistant is told to start GPeeks: the extension for Claude Desktop
(`.mcpb`), made for the app where it lies, and the entry for a configuration by
hand.

`LineSocket.swift`

: The socket in the file system by which `GPeeks --mcp` reaches the running app,
and by which `Tools/uitest` drives the test app (see
[Working on GPeeks](https://github.com/bartTC/GPeeks/blob/main/CONTRIBUTING.md#trying-it-in-the-app)).

`OpeningHours.swift`

: OpenStreetMap's `opening_hours`, as far as GPeeks reads it.

`MapView.swift`

: The map: tiles, annotations, overlays, `updateNSView`.

`TileCache.swift`

: The folder of map tiles and its size limit.

`QuickLookPreview.swift`

: The Quick Look preview of a GPX file: its model, its map, its settings, and
the start of the extension it runs in.

`ElevationPanel.swift`

: The panel below the map: figures, and the elevation profile.

`ClimbList.swift`

: The side panel: the route as a whole (what the estimate assumes, and the
notes), climbs, descents and waypoints, and the editor of a waypoint.

`WaypointMenu.swift`

: The menu of a waypoint, the same on the map, in the profile, in the table of
stages and in the list.

`ClimbMenu.swift`

: The menu of a climb or descent, the same on its flag on the map, on its number
above the profile and in the list.

`SpeedPanel.swift`

: The sport and what its estimate assumes: rider and bike, or a speed on foot.
Shown on the Route tab of the side panel.

`RoutePlan.swift`

: The route as a text.

`RoutePicture.swift`

: The route as a picture, which an assistant asks for and the athlete saves from
the File menu (Save Picture): the map, a map of its own at a fixed size in a
window that never comes onto the screen, once it has loaded and drawn, or the
elevation profile drawn anew; the file it is written to, a JPEG for the map and
a PNG for the profile, which goes back with the answer as it is. The sizes of
the pictures and the quality of the JPEG are set there.

`SettingsView.swift`

: The settings window.

`DefaultApp.swift`

: The app macOS opens a GPX file with, and the apps it could be, for the choice
in Settings › General. macOS keeps the choice, by bundle identifier.

`UpdateCheck.swift`

: Local version, macOS and GPX comparisons, the 24-hour interval and skipped
releases.

`AppUpdates.swift`

: Fetches the update feed and release notes and presents the Mac update window.

`Services.swift`

: Addresses of other servers, and the credits.

`Format.swift`

: `L()`, units, and how numbers, times and dates are written.

`GradePalette.swift`, `TrackColors.swift`

: The colours of the gradient, and of the track on each map.

`StepField.swift`, `StopField.swift`, `WaypointCallout.swift`

: Small views.

`TestHooks.swift`

: What `GPeeksTest.app` can be told and asked; only in builds with `TESTHOOKS`.
