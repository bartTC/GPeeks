---
summary: >-
  What a Hammerhead Karoo shows of a route from GPeeks imported as GPX through
  the Hammerhead Dashboard: waypoints, notes, cut-offs and planned stops.
---

# Hammerhead Karoo

<div><small><em>Last verified on 28 December 2026</em></small></div>

GPX is the format for sending a route with waypoints to a Hammerhead Karoo
through the Hammerhead Dashboard. A waypoint appears only with one of
[nine types](#types-and-symbols), and a FIT course arrives without its
waypoints. Importing a file on the Karoo itself, without the Dashboard, is
unverified.

## File formats

| Format | Via Hammerhead Dashboard                   | Direct     |
| ------ | ------------------------------------------ | ---------- |
| GPX    | Route and waypoints with a recognised type | Unverified |
| FIT    | Route without waypoints                    | Unverified |

After a FIT import, the Dashboard shows the route and none of its waypoints, on
the map or in the route editor. Whether the Karoo shows them after sync is
unverified.

## Waypoints

### Names

The Karoo shows the name of a waypoint when its marker on the map is opened: in
capitals, on up to two lines, with an ellipsis in place of the rest. About 50
characters fit, fewer with wide letters. The Dashboard shows the whole name, so
a name that is cut on the Karoo looks complete there.

Names that differ only after the first 50 characters look the same on the Karoo.
A number at the beginning of each name keeps them apart.

### Types and symbols

The
[Dashboard GPX import](https://support.hammerhead.io/hc/en-us/articles/360004171654-Dashboard-Importing-a-GPX-File)
gives a waypoint a marker only when its `<sym>` and `<type>` hold one of nine
values. Spelling and case matter: `Food` produces a knife and fork, `food`
produces no marker.

| `<sym>` and `<type>` | Dashboard map    | Karoo waypoint list |
| -------------------- | ---------------- | ------------------- |
| `Food`               | Knife and fork   | Knife and fork      |
| `Water`              | Bottle           | Bottle              |
| `Lodging`            | Bed              | Bed                 |
| `Camping`            | Tent             | Tent                |
| `Summit`             | Peak with flag   | Peak with flag      |
| `Danger`             | Warning triangle | Warning triangle    |
| `Parking`            | Car              | Car                 |
| `Geocache`           | Box              | Box                 |
| `Generic`            | White circle     | Pin                 |

A waypoint with any other value has no marker on the Dashboard map, and the
Dashboard has no waypoint list in which it could appear instead. Whether such a
waypoint reaches the Karoo is unverified, so a waypoint that has to appear needs
one of the nine values.

These results hold for a file in which both elements carry the same value. A
file with two different values, or with only one of the two elements, is
unverified.

The route editor of the Dashboard offers 35 types, and the import accepts only
eight of them by the name in the editor's menu: the values above except
`Danger`. A warning needs `Danger`, since the editor's name for it, `Caution`,
produces no marker. Neither do the editor's other types, among them `Control`,
`Restroom`, `Convenience Store`, `Gas Station` and `Ferry`.

Seven of the 14 type names in the following table are among the nine values. The
other seven produce no marker. One of them is `Campground`: a campsite needs
`Camping`.

| Waypoint¹        | GPX `<sym>` and `<type>` | Dashboard map    |
| ---------------- | ------------------------ | ---------------- |
| `04 Food`        | `Food`                   | Knife and fork   |
| `05 Water`       | `Water`                  | Bottle           |
| `06 Shop`        | `Convenience Store`      | No marker        |
| `07 Toilet`      | `Restroom`               | No marker        |
| `08 Lodging`     | `Lodging`                | Bed              |
| `09 Camping`     | `Campground`             | No marker        |
| `10 Checkpoint`  | `Control`                | No marker        |
| `11 Summit`      | `Summit`                 | Peak with flag   |
| `12 Danger`      | `Danger`                 | Warning triangle |
| `13 Parking`     | `Parking`                | Car              |
| `14 Ferry`       | `Ferry`                  | No marker        |
| `15 Transport`   | `Ground Transportation`  | No marker        |
| `16 Gas Station` | `Gas Station`            | No marker        |
| `17 Other`       | `Generic`                | White circle     |

¹ These waypoints come from the [device compatibility tests](device-tests.md).

[The kinds](file-format.md#the-kinds) lists the value that GPeeks writes for
each kind of waypoint in a file for the Karoo.

### Position along the track

Waypoints with the same coordinates share one marker on the Dashboard map. On a
route that passes a place twice, a waypoint for the way out and one for the way
back therefore appear as a single marker. Which of the two names and
descriptions it shows, and whether the Karoo lists both waypoints, is
unverified. Text that the rider needs at both passes belongs in both
descriptions.

A [GPX 1.1](https://www.topografix.com/GPX/1/1/) waypoint has coordinates but no
standard field for its distance along the track, so the file cannot say which
pass a waypoint belongs to.

### Distance from the track

The Dashboard map shows a GPX waypoint at its own coordinates, on the track or
beside it. Waypoints 10 m and 50 m from the track have their markers. Larger
distances are unverified. Whether the Karoo lists a waypoint beside the track
during navigation is unverified.

### Elevation

Whether the Dashboard keeps the elevation of a waypoint (`<ele>`) is unverified.

The Dashboard does not take the ascent of a route from the elevations in the
file alone. A route with the same elevation at every track point is shown with
an ascent, after a GPX import and after a FIT import. The ascent in the
Dashboard can therefore differ from the one GPeeks shows for the same file.

## Notes

When a marker on the Karoo map is opened, up to three lines of the waypoint
description (`<desc>`) appear below the name. The Karoo keeps the line breaks of
the description and wraps a longer line. An ellipsis replaces whatever does not
fit, and the rest cannot be read on the device.

About 25 characters fit on a line, spaces included, or about 75 across the three
lines. Wide letters and words that wrap early leave room for fewer. Each line
break in the description starts a new line, however short the line before it. An
empty line counts as one of the three.

In a file for the Karoo, GPeeks writes the cut-off and the planned stop of a
waypoint as the
[first line of the description](file-format.md#the-standard-elements), and the
note below it. A cut-off alone, such as `by Sat 12:00`, or a stop alone, such as
`Stop 15 min`, takes one line and leaves two for the note. Both together,
`by Sat 12:00 · Stop 15 min`, are 26 characters. Where they wrap onto a second
line, one line is left for the note.

The notes on the route as a whole do not appear on the Karoo.

## Cut-offs and planned stops

GPX has no standard field for a cut-off or a planned stop, so both reach the
Karoo only as text at the beginning of the [waypoint description](#notes). The
Karoo starts no countdown and no rest timer from that text.

GPeeks writes the cut-off as a weekday and a time of day, so it holds whenever
the ride starts.

The timers of a FIT course are no alternative, since a
[FIT course arrives without its waypoints](#file-formats).

## Known issues

Exporting a route from the Dashboard as GPX can remove waypoints and elevations
(`<wpt>` and `<ele>`) and simplify the track. Keep the original GPX file for
later edits.
