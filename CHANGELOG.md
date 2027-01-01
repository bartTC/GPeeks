# Changelog

What is new in GPeeks, for each app: [Mac](#mac), [Companion](#companion) and
the [skill](#skill) for assistants.

## Mac

### [Unreleased]

- [2027-01-01] Changed map flags to coloured symbols on dark grey with solid
  borders for waypoints and dashed grey borders for supply suggestions.
- [2027-01-01] Added Turnaround and Shelter as waypoint types, including
  shelters saved from supply suggestions.
- [2027-01-01] Matched the waypoint icons to Companion and framed them in
  coloured circles in the sidebar.
- [2027-01-01] Changed the supply panel to ask for missing map data and offer a
  shorter search when a wider one needs another region.
- [2027-01-01] Removed the kilometre and time range below the longest gap in the
  supply panel.
- [2027-01-01] Extended supply searches to 25 km from the track and replaced the
  300 m default with 500 m.
- [2027-01-01] Centred supply flags and their new Mac popovers over the same
  small map dot so opening a place keeps its position clear.
- [2027-01-01] Removed opening hours and “open” or “closed” labels from supply
  point popups because OpenStreetMap hours are often missing or outdated.
- [2027-01-01] Added Shelter as a separate supply category with its own map
  icon.
- [2027-01-01] Added pinned supply categories in Settings and separate searches
  for campsites, caravan sites and huts.
- [2027-01-01] Removed the opening hours filter from supply suggestions and the
  `open_at_arrival` option from `find_supply`.
- [2026-12-31] Renamed the MCP tool `get_profile` to `get_track`, which now
  gives the coordinates along the track too, so an assistant knows where a route
  runs.
- [2026-12-30] Added Apple Maps Light alongside Apple Maps Dark so the map can
  be light while the rest of the window stays dark.
- [2026-12-30] Renamed the Apple Maps setting from `standard` to `dark` in MCP
  and saved preferences, keeping `standard` as an alias for `dark`.
- [2026-12-30] Added a blue band behind the track on the map to show dusk, night
  and dawn when Day/Night is on.

### [1.3] - 2026-12-29

You can now preview your routes right in Finder. Select a GPX file and press the
space bar to see your route on a map, complete with waypoints, cut-offs and
stops, without opening GPeeks. You can also make GPeeks your default app for GPX
files in Settings › General.

The export preview now shows your original waypoint notes and category labels
and lets you know if your device will shorten or omit them. On Hammerhead Karoo,
cut-off times and stop details now appear at the start of each waypoint’s
description, keeping names easy to read at a glance.

- [2026-12-29] Added three tools for an assistant connected over MCP: setting
  the name of a route, reversing its track and setting the surface of parts of
  it.
- [2026-12-29] Fixed a scroll bar that Settings › Display showed although
  everything fits in the window.
- [2026-12-29] Moved the units and the distance from which a waypoint counts as
  off the track to Settings › Display.
- [2026-12-29] Added the default app for GPX files to Settings › General, to
  make GPeeks the app that a double click in the Finder opens.
- [2026-12-29] Added a Quick Look preview: pressing Space on a GPX file in the
  Finder shows the route on Apple Maps with its waypoints, cut-offs and stops.
- [2026-12-28] Preserved original waypoint notes in the GPX extension, including
  empty notes, when a device needs a different description.
- [2026-12-28] Moved Karoo cut-offs and stops from waypoint names to the start
  of the description.
- [2026-12-28] Added original waypoint notes and category labels to the export
  preview, with warnings for shortened text and notes omitted from Garmin FIT
  courses.

### [1.2] - 2026-12-28

Introduces **Export for Device**. Before you save the route, you can check which
stops might be skipped or renamed on import and preview your plan in Companion’s
timeline. It exports an optimized copy for each bike computer. For Hammerhead
Karoo, GPeeks adds breaks and cut-offs to waypoint names. For Garmin Edge, it
also creates a optimized FIT course file.

- [2026-12-28] Removed the Share button from the toolbar: Export for Device
  shares the route.

- [2026-12-27] Changed the GPS device from a setting of the app to a setting of
  each route, saved in its file. Export for Device replaces On the Device and
  exports a copy for the device, and opening a route no longer rewrites it.

- [2026-12-27] Added the Garmin Edge as a device: its export adds a FIT course,
  which brings waypoint types, planned stops and cut-offs to Garmin Connect.

- [2026-12-27] Added the original waypoint names and route title to saved files,
  so names cut by a device or another program are restored on opening.

- [2026-12-27] Added a Companion preview to Export for Device that shows the
  route as Companion's timeline does, with leg lengths, breaks, cut-offs and
  Markdown notes, and plain text previews in waypoint tooltips and the waypoint
  list.

### [1.1] - 2026-12-27

GPeeks now saves surface data in your GPX files, so you get the same time
estimate offline and in Companion. You can also choose to be notified when a new
version is available. If a plan requires a newer version of GPeeks, it opens in
read-only mode whenever possible. Otherwise, GPeeks asks you to update first. On
out-and-back routes, waypoints you place on the return leg now stay there after
saving. This release also fixes several issues with surface lookups and map
downloads.

- [2026-12-25] Fixed waypoints moving to an earlier pass after saving by keeping
  the selected distance in the GPX file.

- [2026-12-25] Fixed map downloads starting without approval after a failed
  region lookup.

- [2026-12-25] Fixed surface lookups getting stuck when a download was cancelled
  or the elevation data changed.

- [2026-12-25] Added Remove Surface Data and a display switch that shows when
  surface data needs loading.

- [2026-12-25] Added surface data to saved and shared GPX files so the same
  estimate works offline.

- [2026-12-25] Fixed reversed loops reusing surface matches in the original
  direction.

- [2026-12-25] Added links to the documentation, GPeeks website and download
  page in the Help menu.

- [2026-12-25] Added optional update notifications and a manual check that can
  tell whether a newer version supports a GPX file.

- [2026-12-25] Changed “Get the skill” to open the skill download and
  installation instructions on gpeeks.app.

- [2026-12-25] Added GPX compatibility checks so plans that need a newer writer
  can open read-only and plans that need a newer reader prompt for an update.

### [1.0] - 2026-12-20

The first release of GPeeks. Open a GPX route and see it on a map together with
its elevation profile, climbs and surface. Add waypoints, planned stops and
cut-off times, and GPeeks estimates when you will reach each place, whether it
will be light, and where you can find water, food or a bed along the way. The
plan is saved in the GPX file itself.

- Open GPX routes of long-distance and multi-day adventures, one route per
  window, on macOS 14 and later.
- The route on a map: Apple Maps (standard, satellite, hybrid), OpenStreetMap or
  CyclOSM, with kilometre or mile markers.
- The track coloured by gradient, by average gradient over a climb, or by
  surface.
- An elevation profile linked to the map, with distance, elapsed time or clock
  time on its axis and an optional speed line.
- Climbs and descents found in the profile, numbered and categorised, with
  thresholds to set.
- Figures for any section: drag across the profile to zoom map and profile to
  it.
- A time estimate by sport: cycling from power, weight and bike type, with a
  limit on downhill speed; hiking and running from a speed on the flat and a
  rate of climbing. Short breaks and fatigue are taken into account.
- A start time, and from it the time of day at every place on the route, with
  sunrise and sunset and the parts covered at twilight and at night.
- Waypoints in 14 kinds, added on the map or the profile, dragged into place,
  with a note, a planned stop, a cut-off time and the reserve before it.
- Hidden waypoints and groups, kept for yourself and left out of the file for
  the device.
- Stages: the route cut at chosen waypoints, as a table.
- The surface along the route and places of supply (water, shops, petrol
  stations, food, toilets, lodging) from OpenStreetMap, read on the Mac from
  downloaded Geofabrik extracts, with opening hours checked against the time of
  arrival and the longest gap without a source.
- Waypoint symbols for a Hammerhead Karoo or as plain names, and On the Device,
  which shows what the file will hold for a bike computer.
- Notes on the route as a whole.
- A route plan as text: copy, share, save as Markdown or send to Apple Notes.
- Pictures of the map (JPEG) or the elevation profile (PNG) at a fixed size.
- Elevation data from terrain tiles for a track without heights, or to replace
  wrong ones.
- Reverse Track, and Replace Track to take a revised GPX from the organiser
  while keeping waypoints, cut-offs, notes and settings.
- The plan saved in the GPX file itself, by hand or automatically, keeping what
  other programs wrote; undo and redo for every change.
- An MCP server, so that an assistant such as Claude or ChatGPT can read the
  route, change waypoints and settings, zoom the window and take pictures, and a
  prompt for a report on the route.
- A skill for assistants with two scripts that write the GPeeks file format.
- English and German.

## Companion

- [2027-01-01] Changed map pins to match the Mac's waypoint symbols on dark
  grey.
- [2027-01-01] Added Turnaround and Shelter to the waypoint map, timeline and
  type picker.
- [2027-01-01] Adjusted waypoint icon sizes and alignment on the map.
- [2027-01-01] Fixed the missing arrow that opens a long waypoint note on the
  timeline in Safari 27.2 and later.

- [2026-12-28] Kept the times added for Karoo map pins out of waypoint notes.
- [2026-12-28] Added local editing of start times, cut-offs, waypoint names and
  types, and ride and waypoint notes.
- [2026-12-28] Fixed conflicting time margins when a GPX waypoint at the finish
  has an earlier cut-off than the finish time.

- [2026-12-27] Added restoring of waypoint names and route titles that a device
  or another program has cut.

- [2026-12-27] Added Markdown to ride and waypoint notes, with tappable links
  and images that load on request.

- [2026-12-27] Moved the position arrow slightly to the right of the timeline
  when you go off track.

- [2026-12-26] Changed the font to Mona Sans, so Companion looks the same on
  iPhone and Android.

- [2026-12-25] Changed the average speed or pace on the timeline to look like a
  button.

- [2026-12-25] Added Reset ride below “Finished!” on the timeline in place of
  the total distance.

- [2026-12-25] Fixed stops appearing on the first pass when the GPX specifies a
  later visit.

- [2026-12-25] Removed distances and planned times below passed waypoints on the
  timeline.

- [2026-12-25] Removed “Times are approximate” from the off-track timeline.

- [2026-12-25] Made Apple Maps optional on the full map and added a privacy link
  to the dashboard.

- [2026-12-25] Fixed the accessible name of the average speed and pace button to
  match the values it displays.

- [2026-12-25] Added a strip and legend below the elevation profile in the ride
  overview to show the surfaces ahead.

- [2026-12-25] Added support for saved GPX surface data in cycling, hiking and
  running forecasts.

- [2026-12-25] Added an update notice when a GPX needs a newer reader, keeping
  the saved ride intact.

- [2026-12-25] Fixed waypoints appearing as passed when a ride first opens off
  track.

- [2026-12-25] Fixed long cut-off margins to wrap with their label below the
  arrival and cut-off times.

- [2026-12-25] Added a one-time request for a missing average speed or pace when
  the timeline first opens.

- [2026-12-25] Added the planned start, arrival and total time, the distance,
  the ascent and the finish cut-off to the details of Start.

- [2026-12-25] Fixed the distance from the track to show kilometres or miles
  instead of metres or feet when the rider is far off track.

- [2026-12-24] Added a menu to choose between waypoint details and the ride
  overview when the position arrow covers a pin, including Start and Finish.

- [2026-12-24] Fixed a bug that prevented a second tap on the same waypoint in
  Apple Maps from reopening its details.

- [2026-12-24] Added a ride overview showing time remaining, stop allowance,
  upcoming planned breaks and ride settings.

- [2026-12-24] Added the activity type (Ride, Hike or Run) below the route name
  on the dashboard.

- [2026-12-24] Added arrival estimates for hiking and running routes with pace
  in minutes per kilometre or mile for runners.

- [2026-12-23] The first public release of
  [GPeeks Companion](https://companion.gpeeks.app/) lets you follow a GPX route
  on your phone and see updated arrival times for upcoming waypoints, even
  offline.

## Skill

- [2027-01-01] Added support for marking turnarounds and shelters as distinct
  waypoints in GPX files.
- [2027-01-01] Updated supply planning to use the waypoint type for each
  category and keep stops with uncertain opening hours.

- [2026-12-28] Moved Karoo cut-offs and stops to the start of the waypoint
  description in `add_waypoints.py`.
- [2026-12-27] Changed `add_waypoints.py` to write for the device the file
  names; `--profile` replaces `--target`.

- [2026-12-27] Added the original waypoint names and route title to edited
  files, so GPeeks can restore them if a device or another program cuts them.

- [2026-12-25] Added support for saving the intended pass when placing a
  waypoint by kilometre.

- [2026-12-25] Added saved GPX surface data to moving time estimates and target
  speed calculations.

- [2026-12-25] Added GPX compatibility checks to both scripts to prevent edits
  that could discard newer plan data.

- [2026-12-20] The first public release of the GPeeks skill lets an assistant
  such as ChatGPT or Claude add waypoints, cut-off times and settings to your
  GPX files.

[1.0]: https://github.com/bartTC/GPeeks/releases/tag/v1.0
[1.1]: https://github.com/bartTC/GPeeks/compare/v1.0...v1.1
[1.2]: https://github.com/bartTC/GPeeks/compare/v1.1...v1.2
[1.3]: https://github.com/bartTC/GPeeks/compare/v1.2...v1.3
[unreleased]: https://github.com/bartTC/GPeeks/compare/v1.3...HEAD
