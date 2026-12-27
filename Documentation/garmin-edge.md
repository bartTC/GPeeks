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

Garmin Connect takes the type of a course point, and with it the symbol, from
the type in the file. The symbols on the Edge remain unverified.

On GPX import, Connect reads `<type>` and ignores `<sym>`. The name of one of
its [course point types](#course-point-types-in-garmin-connect) gives that type,
in any capitalisation and with an underscore or a space between the words:
`AID_STATION`, `Aid Station` and `aid_station` all become an aid station. Five
of the names are exceptions, marked in the list of types. Any other name gives a
generic point with a flag.

A FIT course states the type as a number. A course point with a number that
Connect does not know is missing after import.

Of the 14 waypoint types below, five have a GPX type that is the name of a
Connect type, and the GPX import gives them their symbol. The other nine receive
a flag. The last two columns show the course point type that Connect retained on
FIT export and its number in the FIT file.

| Waypoint¹        | GPX type                | GPX symbol in Connect | Exported FIT type | FIT number |
| ---------------- | ----------------------- | --------------------- | ----------------- | ---------- |
| `04 Food`        | `Food`                  | Restaurants           | `Food`            | 4          |
| `05 Water`       | `Water`                 | Water                 | `Water`           | 3          |
| `06 Shop`        | `Convenience Store`     | Generic               | `Store`           | 48         |
| `07 Toilet`      | `Restroom`              | Generic               | `Toilet`          | 39         |
| `08 Lodging`     | `Lodging`               | Lodging               | `Lodging`         | 93         |
| `09 Camping`     | `Campground`            | Generic               | `Campsite`        | 27         |
| `10 Checkpoint`  | `Control`               | Generic               | `Checkpoint`      | 35         |
| `11 Summit`      | `Summit`                | Summit                | `Summit`          | 1          |
| `12 Danger`      | `Danger`                | Danger                | `Danger`          | 5          |
| `13 Parking`     | `Parking`               | Generic               | `Generic`         | 0          |
| `14 Ferry`       | `Ferry`                 | Generic               | `Transport`       | 51         |
| `15 Transport`   | `Ground Transportation` | Generic               | `Transport`       | 51         |
| `16 Gas Station` | `Gas Station`           | Generic               | `Generic`         | 0          |
| `17 Other`       | `Generic`               | Generic               | `Generic`         | 0          |

¹ These waypoints come from the [device compatibility tests](device-tests.md).

On GPX import, Connect gives `Plain` (type `Generic`) and `Unknown` (type
`Zeta99`) the same flag. In FIT, `14 Ferry` and `15 Transport` share the type
`Transport`, so Connect shows a bus for both.

Connect has no type for parking or a gas station, so `13 Parking` and
`16 Gas Station` stay generic in either format. It has types for a store, a
toilet, a campsite, a checkpoint and transport. The GPX import assigns them by
the names `Store`, `Toilet`, `Campsite`, `Checkpoint` and `Transport`, but not
by the GPX types in the table.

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

Garmin Connect on the web has 58 types for a course point, in seven groups. The
table lists each type by its identifier in Connect, with the number that stands
for it in a FIT file and the result of a GPX import with the identifier in
`<type>`. The group names are translated from the German interface.

| Group              | Type                   | FIT number | GPX import      |
| ------------------ | ---------------------- | ---------- | --------------- |
| General            | `GENERIC`              | 0          | Type recognised |
| General            | `GENERAL_DISTANCE`     | 30         | Type recognised |
| General            | `MILE_MARKER`          | 34         | Type recognised |
| General            | `INFO`                 | 53         | Type recognised |
| General            | `SERVICE`              | 31         | Type recognised |
| Aid station        | `AID_STATION`          | 28         | Type recognised |
| Aid station        | `FIRST_AID`            | 9          | Type recognised |
| Aid station        | `FOOD`                 | 4          | Type recognised |
| Aid station        | `WATER`                | 3          | Type recognised |
| Aid station        | `ENERGY_GEL`           | 32         | Type recognised |
| Aid station        | `SPORTS_DRINK`         | 33         | Type recognised |
| Cycling            | `SPRINT`               | 15         | Type recognised |
| Cycling            | `HORS_CATEGORY`        | 14         | Type recognised |
| Cycling            | `FIRST_CATEGORY`       | 13         | Type recognised |
| Cycling            | `SECOND_CATEGORY`      | 12         | Type recognised |
| Cycling            | `THIRD_CATEGORY`       | 11         | Type recognised |
| Cycling            | `FOURTH_CATEGORY`      | 10         | Type recognised |
| Personal           | `TOILET`               | 39         | Type recognised |
| Personal           | `SHOWER`               | 40         | Type recognised |
| Personal           | `GEAR`                 | 41         | Type recognised |
| Personal           | `NAVAID`               | 50         | Type recognised |
| Personal           | `TRANSPORT`            | 51         | Type recognised |
| Landmark           | `TRANSITION`           | 49         | Type recognised |
| Landmark           | `CHECKPOINT`           | 35         | Type recognised |
| Landmark           | `MEETING_SPOT`         | 37         | Type recognised |
| Landmark           | `CAMPSITE`             | 27         | Type recognised |
| Landmark           | `SHELTER`              | 36         | Type recognised |
| Landmark           | `REST_AREA`            | 29         | Type recognised |
| Landmark           | `RACE_OBSTACLE_START`  | 54         | Type recognised |
| Landmark           | `RACE_OBSTACLE_END`    | 55         | Type recognised |
| Landmark           | `SUMMIT`               | 1          | Type recognised |
| Landmark           | `TUNNEL`               | 44         | Type recognised |
| Landmark           | `BRIDGE`               | 45         | Type recognised |
| Landmark           | `VALLEY`               | 2          | Type recognised |
| Landmark           | `OVERLOOK`             | 38         | Type recognised |
| Landmark           | `STORE`                | 48         | Type recognised |
| Hazard             | `ALERT`                | 52         | Type recognised |
| Hazard             | `DANGER`               | 5          | Type recognised |
| Hazard             | `OBSTACLE`             | 46         | Unverified      |
| Hazard             | `CROSSING`             | 47         | Unverified      |
| Hazard             | `STEEP_INCLINE`        | 43         | Unverified      |
| Hazard             | `SHARP_CURVE`          | 42         | Unverified      |
| Points of interest | `CONVENIENCE`          | 84         | Unverified      |
| Points of interest | `RESTROOM`             | Unknown    | Generic point   |
| Points of interest | `WATER_STOP`           | 86         | Unverified      |
| Points of interest | `COFFEE_SHOP`          | 87         | Type recognised |
| Points of interest | `BIKE_SHOP_AND_REPAIR` | Unknown    | Generic point   |
| Points of interest | `PARK`                 | 88         | Type recognised |
| Points of interest | `WINERY_OR_BREWERY`    | 89         | Generic point   |
| Points of interest | `BANK_OR_ATM`          | 90         | Type recognised |
| Points of interest | `RESTAURANT`           | Unknown    | Generic point   |
| Points of interest | `EMERGENCY`            | 98         | Type recognised |
| Points of interest | `RECREATION`           | 91         | Type recognised |
| Points of interest | `ATTRACTION`           | 92         | Type recognised |
| Points of interest | `LODGING`              | 93         | Type recognised |
| Points of interest | `TRANSPORTATION`       | 94         | Generic point   |
| Points of interest | `SHOPPING`             | 95         | Type recognised |
| Points of interest | `COMMUNITY`            | 96         | Type recognised |

Connect read every number in the table on FIT import. The numbers up to 53 are
those of the
[public FIT profile](https://github.com/garmin/fit-python-sdk/blob/main/garmin_fit_sdk/profile.py),
which does not list the numbers from 54. Connect labels 86 as water and 94 as
transport, like `WATER` and `TRANSPORT`. That the two numbers are `WATER_STOP`
and `TRANSPORTATION` follows from the shared labels.

Connect also keeps a course point with the number 78, 82, 83, 85 or 97, but
shows no type for it. It dropped the course points with the other numbers that
were tried: 26, 56 to 77, 79 to 81 and 99 to 110.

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
