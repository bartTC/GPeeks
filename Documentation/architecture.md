# Architecture

How the code of GPeeks is laid out, and the rules it keeps. Why some things are
not done the usual way is in [Decisions](decisions.md).

GPeeks is a Swift package with one executable target (`Sources/GPeeks`, one flat
folder), one test target and no dependencies. The interface is SwiftUI, with
AppKit where SwiftUI does not reach: the map, the toolbar, some text fields,
popovers, the windows.

Start with the file-to-window flow to follow a feature. Changes to behaviour
belong in the window’s `ViewerModel`; views read it and call it. Route settings
travel in the GPX file, app preferences stay on the Mac, and map updates reuse
unchanged objects. The source-file table at the end helps locate each
implementation.

## From a file to the window

1. **Opening.** A file comes from the open panel, the list of recent files, a
   drop or the Finder (`ViewerModel.openInBackground`,
   `ViewerModel.openFromOutside`). A file that is open in another window brings
   that window to the front.
2. **Reading.** `DocumentReader` runs file access and parsing on a worker queue.
   The window accepts results only for the current request, and asks again if
   edits were made while reading. The timer also reads external changes in the
   background. `GPXLoader.load` (`GPX.swift`) parses the file and returns a
   `GPXTrack`: the points with their distance from the start, the track in
   stretches of about 100 m with their gradient, the runs of one gradient band
   for the map, the waypoints with their place along the track, and the settings
   the file carries. Original waypoint XML is also retained so hidden and
   transferred waypoints keep foreign fields.
3. **Showing.** `ViewerModel.show` takes the track over and works out what
   follows from it at once: the time estimate (`TimeEstimate`), the climbs and
   descents (`GPXLoader.detectClimbs`), the time zone, and with a start time the
   dark parts and the sunsets and sunrises.
4. **What takes longer** comes afterwards, each in a task of its own, and only
   where it is wanted: the surface (`SurfaceLoader`), the places of supply
   (`SupplyLoader`), heights for a file that has none (`ElevationLoader`). Each
   task remembers `loadCount` as it started; a result that arrives for a file
   that is no longer the open one is dropped. File and window transitions
   invalidate the generation and cancel all file tasks, including geocoding.
   Geocoder results are applied on the MainActor and checked against the
   generation even after a cache hit.
5. **Changing.** A view calls the model; the model changes waypoints or
   settings, records a step for undo, and marks the file as changed.
6. **Saving.** Automatic saves use an immutable `DocumentSave` request and a
   `DocumentSaveJob` worker. Edits during a write remain dirty; explicit saving
   and file/window transitions join the worker before changing the document.
   Explicit saves remain synchronous so discard decisions can depend on their
   result. `GPXWriter.write` (`Waypoints.swift`) takes the text of the file on
   disk and replaces only what GPeeks owns.
   [Reading and writing the GPX file](reading-and-writing-gpx.md) has the whole
   of it.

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
  (`SettingsView`), in the toolbar and in the panels: units, the kind of map,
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

- A change sets `hasUnsavedChanges`. With the setting to save every change
  immediately, the file is written two seconds after the last change, so that
  keystrokes and a drag are one writing.
- The model looks once a second whether another program has written the open
  file. A newer file is read once it has stayed the same for one more look, so
  that a program still writing is not caught half way. GPeeks then asks whether
  to reload it; a setting spares the question while nothing is unsaved.
- The share button hands on the file as saving would write it now (`SharedGPX`),
  not the file on disk.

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

The reason is what the other way looks like: `removeAnnotations(all)` followed
by `addAnnotations(all)`, or the same for overlays, makes everything on the map
flicker once, and the user sees it at every click. This mistake has been made
and reported many times, which is why `MapUpdateTests` exists.

When the window, and with it the map, gets larger or smaller, the map shows the
same part of the world as before, as large as it fits (`MapContainer`): a window
made full screen shows the track larger, not more of the land around it. That
part is what the user last moved or zoomed to, or the track fitted in; a change
of size does not count, so the map comes back to it when the size does. MapKit's
own way, which keeps the scale, would show the track small in the middle of a
large window. `MapSizeTests` holds this.

A map of tiles keeps to whole zoom levels there, and where the track or a part
of it is fitted in (`MapContainer.wholeLevels`). A tile server has pictures of
whole levels only, and between two of them the tiles are drawn larger or smaller
than they are, and blurred. The map takes the next level that still shows all of
the part, so it may show up to twice as much around it. A zoom by hand stays
where the user put it. Apple's maps are drawn anew for every scale and need none
of this.

The tiles drawn are those that are 256 points wide (`TileSource.level`). On a
screen with two pixels to a point, a pixel of a tile is two by two of the
screen, and the letters of the map are as large as its makers drew them. A level
finer, the tiles would be exact to the pixel and the letters half as large, too
small to read.

GPeeks is always dark, whatever the system is set to (`AppDelegate`).

## OpenStreetMap data stays on the Mac

`OSMData.swift` downloads the Geofabrik extracts of the regions a track runs
through and reads the PBF format with a parser of its own, just enough of it to
get the ways and places near the track. `MapDataLoader` handles region lookup,
download consent and downloads for both readers. `SurfaceLoader` and
`SupplyLoader` both read from these files, and both keep what they found for a
track in a cache. See [Surface](surface.md),
[Places of supply and opening hours](supply.md) and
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
assistant, such as the one for a report on a route: it names tools to read and
holds nothing of a route. See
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

| File                                                          | What is in it                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| ------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `main.swift`                                                  | The app, its windows and menus, and the command line modes.                                                                                                                                                                                                                                                                                                                                                                                                     |
| `ViewerModel.swift`                                           | The model of a window: file, track, waypoints, undo, saving, and what is loaded for them.                                                                                                                                                                                                                                                                                                                                                                       |
| `ContentView.swift`                                           | The window: map, the panels around it.                                                                                                                                                                                                                                                                                                                                                                                                                          |
| `Toolbar.swift`                                               | The toolbar of a window: an `NSToolbar` whose items read the model and call it.                                                                                                                                                                                                                                                                                                                                                                                 |
| `Dashboard.swift`                                             | The window without a file: the recently opened files as cards.                                                                                                                                                                                                                                                                                                                                                                                                  |
| `DocumentReader.swift`, `DocumentSave.swift`                  | Background file reads and automatic writes, with immutable save requests.                                                                                                                                                                                                                                                                                                                                                                                       |
| `MapDataLoader.swift`                                         | Shared map-region lookup, consent and downloads.                                                                                                                                                                                                                                                                                                                                                                                                                |
| `FileBenchmark.swift`                                         | Repeatable timings for GPX reading and writing without a window.                                                                                                                                                                                                                                                                                                                                                                                                |
| `XMLText.swift`                                               | Original-text XML element boundaries for preserving comments and foreign content during saves.                                                                                                                                                                                                                                                                                                                                                                  |
| `GPX.swift`                                                   | `GPXLoader` and what it returns: track, points, stretches, climbs, waypoints.                                                                                                                                                                                                                                                                                                                                                                                   |
| `Waypoints.swift`                                             | `WaypointKind`, `FileSettings`, the devices, and `GPXWriter`.                                                                                                                                                                                                                                                                                                                                                                                                   |
| `WaypointMapping.swift`                                       | The words by which the kind of a waypoint from another program is guessed.                                                                                                                                                                                                                                                                                                                                                                                      |
| `DeviceTable.swift`                                           | What becomes of each waypoint, and of the notes on the route, on the device the file is written for.                                                                                                                                                                                                                                                                                                                                                            |
| `RideModel.swift`, `TimeEstimate.swift`                       | The numbers of the time estimate (`RideModel` for a bike, `FootModel` on foot), and the model; also `Sport`, `RideSettings`, `FootSettings` and `ClimbSettings`.                                                                                                                                                                                                                                                                                                |
| `Sun.swift`                                                   | Where the sun stands.                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| `DaylightPlan.swift`, `PlannedStops.swift`                    | Daylight spans and sun crossings, with cumulative planned-stop times for repeated arrival queries.                                                                                                                                                                                                                                                                                                                                                              |
| `RouteTimes.swift`                                            | When the athlete is where, for one set of settings: time since the start, time of day, the reserve before a cut-off, moving time at night. The window has those of the file's settings; an assistant asks for others.                                                                                                                                                                                                                                           |
| `Stages.swift`                                                | The stages, and their table.                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `Elevation.swift`                                             | `ElevationLoader`: heights from terrain tiles.                                                                                                                                                                                                                                                                                                                                                                                                                  |
| `OSMData.swift`                                               | The Geofabrik extracts and the PBF parser.                                                                                                                                                                                                                                                                                                                                                                                                                      |
| `Surface.swift`                                               | `SurfaceKind` and `SurfaceLoader`.                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `Supply.swift`                                                | `SupplyLoader` and the panel.                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `RouteInfo.swift`                                             | What GPeeks works out for a route as rows of JSON: what the tools for an assistant answer with.                                                                                                                                                                                                                                                                                                                                                                 |
| `MCPServer.swift`, `MCPTools.swift`, `MCPPrompts.swift`       | GPeeks as a server of the Model Context Protocol for an assistant: the protocol and `GPeeks --mcp`, which the assistant starts; the tools, with what each answers from the routes open in the windows and what it changes there; and the prompts, the texts a user picks in the assistant.                                                                                                                                                                      |
| `AgentSetup.swift`                                            | How an assistant is told to start GPeeks: the extension for Claude Desktop (`.mcpb`), made for the app where it lies, and the entry for a configuration by hand.                                                                                                                                                                                                                                                                                                |
| `LineSocket.swift`                                            | The socket in the file system by which `GPeeks --mcp` reaches the running app, and `Tools/uitest` the test app.                                                                                                                                                                                                                                                                                                                                                 |
| `OpeningHours.swift`                                          | OpenStreetMap's `opening_hours`, as far as GPeeks reads it.                                                                                                                                                                                                                                                                                                                                                                                                     |
| `MapView.swift`                                               | The map: tiles, annotations, overlays, `updateNSView`.                                                                                                                                                                                                                                                                                                                                                                                                          |
| `TileCache.swift`                                             | The folder of map tiles and its size limit.                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `ElevationPanel.swift`                                        | The panel below the map: figures, and the elevation profile.                                                                                                                                                                                                                                                                                                                                                                                                    |
| `ClimbList.swift`                                             | The side panel: the route as a whole (what the estimate assumes, and the notes), climbs, descents and waypoints, and the editor of a waypoint.                                                                                                                                                                                                                                                                                                                  |
| `WaypointMenu.swift`                                          | The menu of a waypoint, the same on the map, in the profile, in the table of stages and in the list.                                                                                                                                                                                                                                                                                                                                                            |
| `ClimbMenu.swift`                                             | The menu of a climb or descent, the same on its flag on the map, on its number above the profile and in the list.                                                                                                                                                                                                                                                                                                                                               |
| `SpeedPanel.swift`                                            | The sport and what its estimate assumes: rider and bike, or a speed on foot. Shown on the Route tab of the side panel.                                                                                                                                                                                                                                                                                                                                          |
| `RoutePlan.swift`                                             | The route as a text.                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `RoutePicture.swift`                                          | The route as a picture, which an assistant asks for and the athlete saves from the File menu (Save Picture): the map, a map of its own at a fixed size in a window that never comes onto the screen, once it has loaded and drawn, or the elevation profile drawn anew; the file it is written to, a JPEG for the map and a PNG for the profile, which goes back with the answer as it is. The sizes of the pictures and the quality of the JPEG are set there. |
| `SettingsView.swift`                                          | The settings window.                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `Services.swift`                                              | Addresses of other servers, and the credits.                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `Format.swift`                                                | `L()`, units, and how numbers, times and dates are written.                                                                                                                                                                                                                                                                                                                                                                                                     |
| `GradePalette.swift`, `TrackColors.swift`                     | The colours of the gradient, and of the track on each kind of map.                                                                                                                                                                                                                                                                                                                                                                                              |
| `StepField.swift`, `StopField.swift`, `WaypointCallout.swift` | Small views.                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `TestHooks.swift`                                             | What `GPeeksTest.app` can be told and asked; only in builds with `TESTHOOKS`.                                                                                                                                                                                                                                                                                                                                                                                   |
