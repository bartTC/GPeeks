# How Companion handles GPX files

A GPX file supplies the geometry of a ride. The GPeeks extensions can also
supply a plan, including the sport and settings used to estimate moving time.
Companion reads the file locally. Its copy of the plan and the progress of the
ride stay separate from the original file.

## File compatibility

Companion checks the [minimum reader level](file-format.md#file-compatibility)
on import and on reopening a saved ride. It accepts a file without a declaration
or with reader level 1 or 2. A higher level requires an update. A malformed or
repeated declaration prevents import. A valid writer level of 3 still allows a
ride at reader level 2 because Companion never rewrites the GPX.

## Tracks and routes

Companion reads the character encoding from the XML declaration, a byte order
mark or, by default, UTF-8. It rejects malformed XML, a document type
declaration and a root element other than `gpx`.

Valid track points (`trkpt`) take precedence over route points (`rtept`). Only a
file with no valid track points falls back to routes. At least one segment or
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

As on the Mac, [ascent and descent](distance-and-climbs.md) count changes of at
least 3 m from the last accepted height. Missing heights are skipped. The
[time estimate](companion-speed.md) interpolates the original valid heights
separately. The 3 m rule applies only to the ascent and descent totals.

## Waypoints and legs

A valid [selected position](file-format.md#a-selected-position-along-the-track)
sets the waypoint distance, even on a later pass. Otherwise the nearest recorded
track point supplies the distance. The first point wins a tie. Without a
selected position, a waypoint more than 1,000 m from its nearest point keeps its
coordinates and notes but has no distance along the route. This import limit is
independent of the [live GPS limits](companion-gps.md).

Distinct distances of visible waypoints divide the track into legs. Waypoints at
the same distance share an arrival time. A hidden waypoint does not split a leg,
but a planned stop there still delays later arrivals.

## Ride and waypoint notes

Companion reads the [ride notes](file-format.md#the-notes-on-the-route) from
`gpeeks:notes` and each waypoint note from its GPX `<desc>`. The original text
stays in the file. Companion formats Markdown locally, including offline.

For example, `**Last ferry** at *18:30* [Timetable](https://example.org/ferry)`
gives the departure a bold label, an italic time and a link named Timetable. A
web address beginning with `https://` or `http://` also works on its own.
Companion preserves single line breaks and treats HTML as text.

Companion formats each note up to 32,768 UTF-16 code units. A longer note stays
in plain text, as does a note that the parser cannot render or that reaches its
nesting limit. This keeps a large paste from delaying the timeline while the
parser works. The limit applies separately to each note and never cuts it short.

An image such as `![Landing stage](https://example.org/pier.jpg)` refers to an
[external file](companion-data.md#external-services). The GPX contains just the
description and address.

## Ride settings and missing data

Companion reads settings, notes, saved surface matches and waypoint details in
the [`urn:gpeeks:gpx:1` extensions](file-format.md). For a waypoint without a
usable stop or cut-off in the extension, it also recognises the corresponding
`Stop … min` and `Cut-off …` entries in the GPX comment.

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

Positive distance, two or more heights, cycling power, system weight, bike type

: A moving time for each stretch and a moving average for the ride.

Positive distance, at least two heights and a sport of `hiking` or `running`

: Flat speed and maximum ascent determine the time on each stretch. Missing
inputs use the initial values for the sport.

Moving time without a planned start

: Elapsed times from the start. A live position and the device clock provide a
basis for arrival times.

Moving time and a planned start

: Planned arrival times and margins at valid cut-offs before the first position
fix.

Companion does not derive a moving average from recorded track point timestamps.
The start of the plan and the time of a live position serve different purposes
in the [arrival calculation](companion-timing.md).

## Ride state

A new import replaces the [saved ride](companion-data.md). Resuming that ride
reapplies local changes to the average, planned stops, start time, cut-offs,
waypoint names and types, and notes. The original GPX stays unchanged. Companion
cannot export these changes. An [alarm request](companion-alarms.md) has no
effect on the plan. The [known issues](known-issues.md) include differences from
the Mac and limits of the device integrations.

## Code reference

In `Companion/src/lib/`, `gpx.ts` reads the file and its extensions. `track.ts`
measures the route and assigns waypoints. `forecast.ts` builds the plan and
projects the rest of the ride.
