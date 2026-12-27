# Garmin Edge

<div><small><em>Last verified on 27 December 2026</em></small></div>

FIT is the preferred format for sending routes with
[planned stops and cut-offs](#cut-offs-and-planned-stops) to the Edge 1050
through Garmin Connect.

## File formats

| Format | Garmin Connect web | Direct     |
| ------ | ------------------ | ---------- |
| GPX    | Supported          | Unverified |
| FIT    | Supported          | Unverified |

## Waypoints

### Names

When saving a course, Garmin Connect shortens waypoint names to the first 15
characters, including spaces.

### Types and symbols

On GPX import, Garmin Connect assigns a specific symbol to five of the 14
waypoint types below. The other nine receive a generic flag.

FIT preserves distinctions that GPX import can lose. Garmin Connect shows
`06 Shop` as a flag when the GPX type is `Convenience Store` and as a storefront
when the FIT type is `Store`. The last column shows the course point types that
Connect retained on FIT export. The symbols on the Edge remain unverified.

| Waypoint¹        | GPX type                | GPX symbol in Connect | Exported FIT type |
| ---------------- | ----------------------- | --------------------- | ----------------- |
| `04 Food`        | `Food`                  | Restaurants           | `Food`            |
| `05 Water`       | `Water`                 | Water                 | `Water`           |
| `06 Shop`        | `Convenience Store`     | Generic               | `Store`           |
| `07 Toilet`      | `Restroom`              | Generic               | `Toilet`          |
| `08 Lodging`     | `Lodging`               | Lodging               | `Lodging` (93)    |
| `09 Camping`     | `Campground`            | Generic               | `Campsite`        |
| `10 Checkpoint`  | `Control`               | Generic               | `Checkpoint`      |
| `11 Summit`      | `Summit`                | Summit                | `Summit`          |
| `12 Danger`      | `Danger`                | Danger                | `Danger`          |
| `13 Parking`     | `Parking`               | Generic               | `Generic`         |
| `14 Ferry`       | `Ferry`                 | Generic               | `Transport`       |
| `15 Transport`   | `Ground Transportation` | Generic               | `Transport`       |
| `16 Gas Station` | `Gas Station`           | Generic               | `Generic`         |
| `17 Other`       | `Generic`               | Generic               | `Generic`         |

¹ These waypoints come from the [device compatibility tests](device-tests.md).

On GPX import, Connect gives `Plain` (type `Generic`) and `Unknown` (type
`Zeta99`) the same flag. In FIT, `14 Ferry` and `15 Transport` share the type
`Transport`, so Connect shows a bus for both.

Connect has 58 [course point types](#course-point-types-in-garmin-connect). None
of them stands for parking or a gas station, so `13 Parking` and
`16 Gas Station` stay generic in either format. Types for a store, a toilet, a
campsite, a checkpoint and transport exist, but the GPX import assigned none of
them to the GPX types in the table.

### Position along the track

Garmin Connect can assign a return stop to the first visit in both GPX and FIT
imports. Both stops remain in the list, but the return leg loses its stop.

`OUT` and `BACK` share coordinates. The FIT file identifies each visit by
distance and timestamp. Connect still places the cut-off for `BACK` on the
outward leg.

| Waypoint | Planned distance | Connect after FIT import |
| -------- | ---------------- | ------------------------ |
| `OUT`    | 12.30 km         | 12.31 km                 |
| `BACK`   | 14.70 km         | 12.31 km                 |

A [GPX 1.1](https://www.topografix.com/GPX/1/1/) waypoint has coordinates but no
standard field for distance along the track. The coordinates match both passes.

### Distance from the track

Three waypoints sit side by side at km 10. After FIT import, Connect lists
`Offset 0 m` and `Offset 10 m` at km 10.01. The FIT export places both on the
track. `Offset 50 m` is missing from both the list and the export.

| Waypoint      | Position in the FIT file | FIT exported from Connect |
| ------------- | ------------------------ | ------------------------- |
| `Offset 0 m`  | On the track             | On the track              |
| `Offset 10 m` | 10 m east                | On the track              |
| `Offset 50 m` | 50 m east                | Missing                   |

`Offset 50 m` was also missing on GPX import. The exact distance limit is
unknown.

### Elevation

For a 15 km FIT course at a constant elevation of 100 m, Connect reported 70 m
of ascent and 67 m of descent. The FIT export also contained a varying elevation
profile.

Garmin Connect includes waypoint elevations in its GPX export. Whether it
preserves the original values or calculates new ones is unknown.

## Cut-offs and planned stops

Garmin Connect has no planned start and no clock times for a course. A cut-off
is a countdown and a planned stop is a rest timer, and Connect stores both as
durations. A cut-off planned as a time of day therefore holds only for a ride
that starts at the planned time.

[Garmin Course Planner](https://support.garmin.com/en-US/?faq=aisqGZTLwH5LvbExSdO6L6)
supports a countdown to a cut-off and a rest timer on compatible devices. Garmin
Connect reads both as separate values from FIT. Their operation on the Edge 1050
remains unverified.

### Planned start

The start of a course in Garmin Connect has a distance, an elevation and a note,
but no time. A FIT file carries the planned start as the timestamp of its first
track point. Connect shows no start time after import, and its
[FIT export](#fit-courses-transferred-through-garmin-connect) has no valid
timestamps.

### Waypoint cut-offs

Connect takes a cut-off as hours, minutes and seconds and sets up a countdown by
whose end the waypoint has to be reached. It has no field for the time of day at
which a waypoint closes.

With a planned start at 06:00 and a cut-off of 07:00 at `BACK`, the
[FIT timer](#fit-timer-fields) stores the 60 minutes between those times and
Connect shows `01:00:00`. If the countdown begins when the ride starts, a
departure at 06:20 lets it run until 07:20, 20 minutes after the waypoint has
closed. When the Edge 1050 starts the countdown is unverified.

### Finish cut-off

The finish closes at 07:15, 75 minutes after the planned start. Connect shows
`01:15:00` on the automatic finish, a countdown like the one at a waypoint. This
cut-off belongs to the course. A cut-off attached to a waypoint applies only to
that waypoint, even if it coincides with the finish.

### Planned stops

The three-minute break at `OUT` stays the same regardless of the start time.
Connect shows `03:00` at `OUT` and keeps the separate `01:00:00` cut-off at
`BACK` even when it assigns both points to the same visit.

## Known issues

- **GPX and FIT import.** Stops on the return leg can move to the outbound leg
  and waypoints beside the track can disappear.
- **Clock times.** A cut-off reaches Connect as a countdown without a time of
  day, and a course has no planned start. After a late departure the countdown
  can end later than the cut-off.
- **GPX export.** Connect exports waypoint coordinates, elevation, name and
  type. It omits the rest break and waypoint cut-off. The FIT export retains
  both timers.
- **FIT export at the finish.** When a named point coincides with the finish,
  Connect can omit the separate point on export. Store a deadline for the whole
  course on the course itself.

## Additional Notes

The results cover GPX and FIT imports into Garmin Connect on the web. Direct
imports and behaviour on the Edge 1050 after sync remain unverified.

### Course point types in Garmin Connect

Garmin Connect on the web offers 58 types for a course point, in seven groups.
Each type is listed by its identifier in Connect. The labels depend on the
interface language. The group names are translated from the German interface.

**Group**

: **Course point types**

General

: `GENERIC`, `GENERAL_DISTANCE`, `MILE_MARKER`, `INFO`, `SERVICE`

Aid station

: `AID_STATION`, `FIRST_AID`, `FOOD`, `WATER`, `ENERGY_GEL`, `SPORTS_DRINK`

Cycling

: `SPRINT`, `HORS_CATEGORY`, `FIRST_CATEGORY`, `SECOND_CATEGORY`,
`THIRD_CATEGORY`, `FOURTH_CATEGORY`

Personal

: `TOILET`, `SHOWER`, `GEAR`, `NAVAID`, `TRANSPORT`

Landmark

: `TRANSITION`, `CHECKPOINT`, `MEETING_SPOT`, `CAMPSITE`, `SHELTER`,
`REST_AREA`, `RACE_OBSTACLE_START`, `RACE_OBSTACLE_END`, `SUMMIT`, `TUNNEL`,
`BRIDGE`, `VALLEY`, `OVERLOOK`, `STORE`

Hazard

: `ALERT`, `DANGER`, `OBSTACLE`, `CROSSING`, `STEEP_INCLINE`, `SHARP_CURVE`

Points of interest

: `CONVENIENCE`, `RESTROOM`, `WATER_STOP`, `COFFEE_SHOP`,
`BIKE_SHOP_AND_REPAIR`, `PARK`, `WINERY_OR_BREWERY`, `BANK_OR_ATM`,
`RESTAURANT`, `EMERGENCY`, `RECREATION`, `ATTRACTION`, `LODGING`,
`TRANSPORTATION`, `SHOPPING`, `COMMUNITY`

The last group has a second type for a toilet (`RESTROOM` beside `TOILET`), for
water (`WATER_STOP` beside `WATER`), for food (`RESTAURANT` beside `FOOD`) and
for transport (`TRANSPORTATION` beside `TRANSPORT`). Whether Connect or the Edge
treats the two types of a pair differently is unverified.

The
[public FIT profile](https://github.com/garmin/fit-python-sdk/blob/main/garmin_fit_sdk/profile.py)
numbers its course point types from 0 to 53. It has a type of the same name for
40 of the 42 types in the first six groups. `RACE_OBSTACLE_START`,
`RACE_OBSTACLE_END` and the 16 points of interest are missing from it. Connect
exported a lodging course point as type 93. The FIT numbers of the other 17
types are unverified.

### FIT timer fields

FIT stores the break and both cut-offs as durations in milliseconds. Connect
displays the break in minutes and seconds and the cut-offs in hours, minutes and
seconds.

| Timer          | FIT message       | Field | Milliseconds | In Connect |
| -------------- | ----------------- | ----- | ------------ | ---------- |
| `OUT` break    | Course Point (32) | 15    | 180,000      | `03:00`    |
| `BACK` cut-off | Course Point (32) | 13    | 3,600,000    | `01:00:00` |
| Finish cut-off | Course (31)       | 9     | 4,500,000    | `01:15:00` |

### FIT courses transferred through Garmin Connect

The FIT export from Connect placed both stops at km 12.31 even though the track
still passed the same location again at km 14.71. The
[return stop](#position-along-the-track) had lost its original distance in the
file as well as in the preview.

The export retained all three timers, but contained 601 track points instead of
301 and no valid track or course point timestamps. Connect may rebuild the
course and match points by coordinates. The files alone cannot establish how it
does this. Whether a direct FIT transfer to the Edge 1050 preserves the return
stop remains unverified.
