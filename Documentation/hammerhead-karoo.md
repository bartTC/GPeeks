# Hammerhead Karoo

<div><small><em>Last verified on 27 December 2026</em></small></div>

GPX is the better choice for routes with waypoints in the Hammerhead Dashboard.
The map shows markers for recognised GPX types. A FIT course can appear in the
route library with no visible waypoints.

## File formats

| Format | Via Dashboard                  | Direct     |
| ------ | ------------------------------ | ---------- |
| GPX    | Route and recognised waypoints | Unverified |
| FIT    | Route, no waypoints visible    | Unverified |

For a 15 km route with 22 waypoints, the Dashboard kept the full course title
and displayed 15.0 km for both formats. The Karoo route preview showed the full
title and a distance of 15.02 km.

After FIT import, none of the 22 waypoints appeared on the Dashboard map, even
in the route editor.

## Waypoints

### Types and symbols

The
[GPX import](https://support.hammerhead.io/hc/en-us/articles/360004171654-Dashboard-Importing-a-GPX-File)
recognises eight of the 35 type labels in the Dashboard editor. It also
recognises `Danger` for warnings. The editor calls this `Caution`, which
produces no marker on import.

Spelling and capitalisation matter. `Food` produces a knife and fork, while
`food` produces no marker. None of the editor’s 35 internal values
(`data-value`) produced a marker.

The following waypoints use matching `<sym>` and `<type>` values. Nine of the 17
appeared on the map. The Dashboard has no waypoint list, so a missing marker
alone cannot establish whether the service discarded the waypoint.

| Waypoint¹             | GPX `<sym>` and `<type>` | Dashboard map    |
| --------------------- | ------------------------ | ---------------- |
| `Water 123456789-END` | `Water`                  | Bottle           |
| `Plain`               | `Generic`                | White circle     |
| `Unknown`             | `Zeta99`                 | No marker        |
| `04 Food`             | `Food`                   | Knife and fork   |
| `05 Water`            | `Water`                  | Bottle           |
| `06 Shop`             | `Convenience Store`      | No marker        |
| `07 Toilet`           | `Restroom`               | No marker        |
| `08 Lodging`          | `Lodging`                | Bed              |
| `09 Camping`          | `Campground`             | No marker        |
| `10 Checkpoint`       | `Control`                | No marker        |
| `11 Summit`           | `Summit`                 | Peak with flag   |
| `12 Danger`           | `Danger`                 | Warning triangle |
| `13 Parking`          | `Parking`                | Car              |
| `14 Ferry`            | `Ferry`                  | No marker        |
| `15 Transport`        | `Ground Transportation`  | No marker        |
| `16 Gas Station`      | `Gas Station`            | No marker        |
| `17 Other`            | `Generic`                | White circle     |

¹ These waypoints come from the [device compatibility tests](device-tests.md).

The visible markers above cover seven distinct GPX types. The Dashboard also
displays `Camping` as a tent and `Geocache` as a box.

Waypoint display and navigation alerts on the Karoo remain unverified.

### Names

The Dashboard displays waypoint names in full after GPX import. For example,
`Water 123456789-END` retains its `-END` suffix.

### Position along the track

When a route passes the same location twice,
[GPX 1.1](https://www.topografix.com/GPX/1/1/) has no standard way to specify
which visit a waypoint belongs to.

For example, `OUT` marks a stop on the outward leg and `BACK` marks a stop at
the same coordinates on the return leg. The Dashboard shows a single marker. The
map alone cannot confirm whether both stops were imported.

### Distance from the track

The Dashboard map shows waypoints both on and beside the track. A GPX import
with one waypoint on the track (0 m), one 10 m away and one 50 m away showed all
three markers. Whether the Karoo lists the two off-track waypoints during
navigation remains unverified.

### Elevation

The Dashboard can show elevation gain even when every track point in the
imported GPX or FIT file has the same elevation.

## Known issues

Exporting a route from the Dashboard as GPX can remove waypoints and elevations
(`<wpt>` and `<ele>`) and simplify the track. GPeeks cannot recover the missing
points or elevations from that export.
