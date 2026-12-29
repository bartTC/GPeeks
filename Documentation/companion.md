---
summary: >-
  How Companion reads a GPX file: which points, waypoints and settings it takes
  from it, and what it can show when data is missing.
---

# How Companion handles GPX files

A GPX file supplies the geometry of a ride. The GPeeks extensions can also
supply a plan, including the sport and settings used to estimate moving time.
Companion reads the file locally. Its copy of the plan and the progress of the
ride stay separate from the original file.

## File compatibility

Companion checks the [minimum reader level](file-format.md#file-compatibility)
on import and on reopening a saved ride. The reader level is how much a reader
must understand to use the plan. The writer level is what must survive an edit.
Companion accepts a file without a declaration or with reader level 1 or 2. A
higher level requires an update. A malformed or repeated declaration prevents
import. A valid writer level of 3 does not stop a file with reader level 2 from
opening, because Companion never rewrites the GPX.

## Tracks and routes

Companion reads the character encoding from the XML declaration, a byte order
mark or, by default, UTF-8. It rejects malformed XML, a document type
declaration and a root element other than `gpx`.

As [the format](file-format.md#the-track-and-its-name) has it, valid track
points (`trkpt`) take precedence over route points (`rtept`). Only a file with
no valid track points falls back to its routes (`rte`). At least one segment or
route must contain two valid points for the file to open as a ride. Two isolated
points in separate segments do not form a line.

A point needs a latitude between −90° and 90° and a longitude between −180° and
180°. An elevation outside −500 to 9,000 m is discarded. The point itself still
contributes to distance.

## Distance and elevation

Each segment contributes the sum of the great-circle distances between
successive points, using an Earth radius of 6,371 km. A gap between segments
adds zero distance. For example, two segments of 12 km and 8 km separated by a 3
km ferry crossing give a ride of 20 km.

As on the Mac, [ascent and descent](distance-and-climbs.md#ascent-and-descent)
count changes of at least 3 m from the last accepted height. Missing heights are
skipped. The 3 m rule applies only to the ascent and descent totals. The
[time estimate](companion-speed.md#cycling-model) interpolates the original
valid heights at the boundaries of its stretches, so it uses every valid height,
not only the heights the 3 m rule accepts.

## Waypoints and legs

A valid [selected position](file-format.md#a-selected-position-along-the-track)
sets the waypoint distance. For a place the track passes more than once, the
saved distance names the visit the waypoint belongs to. Otherwise the nearest
recorded track point supplies the distance. The first point wins a tie. Without
a selected position, a waypoint more than 1,000 m from its nearest point keeps
its coordinates and notes but has no distance along the route. A waypoint
exactly 1,000 m away keeps its distance. This import limit is separate from the
[Track distance limit](companion-gps.md#off-track-positions), which governs live
readings and is 100 m by default.

The distinct distances of visible waypoints divide the track into legs. A leg is
the part of the track between two consecutive visible waypoints, with the start
and the finish as the outer ends. Waypoints at the same distance share an
arrival time. A hidden waypoint does not split a leg, but a planned stop there
still delays later arrivals.

## Ride and waypoint notes

Companion reads the [ride notes](file-format.md#the-notes-on-the-route) from
`gpeeks:notes` and each [waypoint note](file-format.md#waypoint-notes) from the
`desc` attribute of `gpeeks:waypoint`, or from the GPX `<desc>` where that
attribute is missing. The original text stays in the file. Companion formats
Markdown locally, including offline; the Mac shows the notes on the route as
they were typed.

For example, `**Last ferry** at *18:30* [Timetable](https://example.org/ferry)`
gives the departure a bold label, an italic time and a link named Timetable. A
web address beginning with `https://` or `http://` also works on its own.
Companion preserves single line breaks and treats HTML as text.

Companion formats each note up to 32,768 UTF-16 code units. A longer note stays
in plain text, as does a note that the parser cannot render, a note with no text
of its own, such as one that holds only link definitions, and a note whose
blocks are nested 99 levels deep or more, one short of the Markdown parser's
limit of 100. This keeps a large paste from delaying the timeline while the
parser works. The limit applies separately to each note and never cuts it short.

An image such as `![Landing stage](https://example.org/pier.jpg)` is shown as a
button labelled Load image, followed by its alt text when it has one and the
host name of the image. The picture is requested only when the button is tapped.
Opening a ride does not download it, and the picture is kept out of the offline
cache, so offline the picture cannot load. An image that does not use HTTPS
shows only its alt text. The GPX contains just the description and address of
the image. See [external services](companion-data.md#external-services).

## Ride settings and missing data

Companion reads settings, notes, [saved surfaces](file-format.md#saved-surface)
and waypoint details in the [`urn:gpeeks:gpx:1` extensions](file-format.md). For
a waypoint whose extension has no usable stop or cut-off, it reads the GPX
comment instead. The comment is split at semicolons. A part such as
`Cut-off 2026-07-12T14:30:00+02:00` is a cut-off when its date and time has
seconds and either `Z` or an offset of the form `±hh:mm`. A part such as
`Stop 15 min` is a stop of 15 minutes. A stop of zero or less, or a number that
cannot be read, means no stop. A cut-off in any other form gives the waypoint no
cut-off.

A [saved surface](file-format.md#saved-surface) changes the
[moving time](companion-speed.md#saved-surface) of individual stretches. It
cannot supply missing heights or cycling settings.

**Available data**

: **Result**

Track or route alone

: Distances and waypoint order. A moving average is needed for a time estimate.

Cycling track with heights but no rider or bike settings

: Ascent and descent are available. The heights alone cannot determine a cycling
speed.

Positive distance, two or more heights, average power, system weight, bike type

: A moving time for each stretch and a moving average for the ride. The estimate
needs an average between 0.1 and 99.9 km/h, as described in
[files without an estimate](companion-speed.md#files-without-an-estimate).

Positive distance, at least two heights and a sport of `hiking` or `running`

: The speed on the flat and the maximum ascent per hour determine the time on
each stretch. Missing or invalid inputs use the initial values for the sport, as
listed in [hiking and running](companion-speed.md#hiking-and-running).

Moving time without a planned start

: Elapsed times from the start. Once a live position is available, the device
clock supplies the reference for arrival times.

Moving time and a planned start

: Planned arrival times and
[margins](companion-timing.md#time-to-a-destination), the time left before a
cut-off, at valid cut-offs. Once a live position is available, the device clock
supplies the reference for arrival times and margins.

Companion does not derive a moving average from recorded track point timestamps.
The planned start sets the planned arrival times. A live position with the
device clock sets the arrival times during the ride. Without an estimate, a
moving average entered by hand supplies the relation between distance and time
([files without an estimate](companion-speed.md#files-without-an-estimate)).

## Ride state

A new import replaces the
[saved ride](companion-data.md#replacement-reset-and-recovery) and clears its
local changes. Resuming a saved ride reapplies the local changes to the moving
average, planned stops, start time, cut-offs, waypoint names and kinds, and
notes. A reset keeps the local changes and clears only the progress. The
original GPX stays unchanged. Companion cannot export these changes, so they
exist only on this device and are lost when a new import replaces the ride. An
[alarm request](companion-alarms.md) has no effect on the plan. The
[known issues](known-issues.md) include differences from the Mac and the
[limits of the device and browser](known-issues.md#device-and-browser-limits).

## Code reference

In `Companion/src/lib/`, `gpx.ts` reads the file and its extensions. `track.ts`
measures the route and assigns waypoints. `forecast.ts` builds the plan and
projects the rest of the ride.
