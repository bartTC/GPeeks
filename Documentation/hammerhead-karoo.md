# Hammerhead Karoo

<div><small><em>Last verified on 28 December 2026</em></small></div>

For routes with waypoints, the Hammerhead Karoo can display
[GPX map pins](#waypoints) after sync through the Hammerhead Dashboard. A FIT
course can appear in the Dashboard library without visible waypoints.

## File formats

| Format | Via Dashboard                  | Direct     |
| ------ | ------------------------------ | ---------- |
| GPX    | Route and recognised waypoints | Unverified |
| FIT    | Route, no waypoints visible    | Unverified |

## Waypoints

### Names

The Karoo displays waypoint names in capitals and wraps them across up to two
lines on a map pin. An ellipsis replaces the rest, even when the Dashboard shows
the full name. Allow about 50 characters for the whole name. Wide letters can
leave room for fewer. Putting a stop number first keeps similar names distinct.

### Types and symbols

The
[Dashboard GPX import](https://support.hammerhead.io/hc/en-us/articles/360004171654-Dashboard-Importing-a-GPX-File)
recognises nine values when `<sym>` and `<type>` match. Spelling and case
matter. For example, `Food` produces a knife and fork, while `food` produces no
marker. A warning needs `Danger`, even though the Dashboard editor calls it
`Caution`.

The Karoo waypoint list uses the same symbols as the Dashboard map, except for
`Generic`, which appears as a pin on the Karoo and a white circle in the
Dashboard. Both show a tent for `Camping` and a box for `Geocache`.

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

A missing marker does not establish whether the Dashboard discarded the
waypoint. The Dashboard has no separate waypoint list.

### Position along the track

The Dashboard shows a single marker for GPX waypoints at the same coordinates.
On an out-and-back route, that marker cannot distinguish the outward stop from
the return stop. [GPX 1.1](https://www.topografix.com/GPX/1/1/) has no standard
field for the intended visit.

### Distance from the track

The Dashboard map shows GPX waypoints on the track and at offsets of 10 m and 50
m. The maximum offset and the availability of off-track stops during navigation
on the Karoo remain unverified.

### Elevation

The Dashboard can show elevation gain even when every track point in the
imported GPX or FIT file has the same elevation.

## Notes

Karoo map pins show up to three lines of the GPX waypoint description (`<desc>`)
below the name. The Karoo preserves line breaks and wraps long lines. An
ellipsis replaces any remaining text, which is unavailable on the device. Route
notes do not appear on the Karoo.

Allow about 25 characters per line, including spaces, or about 75 characters
across all three lines. Wide letters and word breaks can reduce that number.
Each manual line break starts a new line, even if the previous one is short. A
blank line counts as one of the three.

A single line of times leaves two lines for the note. If the times wrap onto a
second line, only the first line of the note fits.

## Cut-offs and planned stops

A cut-off and planned stop in the description appear as plain text. They share
space with the note and do not start a countdown or a rest timer.

## Known issues

Exporting a route from the Dashboard as GPX can remove waypoints and elevations
(`<wpt>` and `<ele>`) and simplify the track. Keep the original GPX file for
later edits.
