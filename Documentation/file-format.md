# The GPeeks file format

What GPeeks keeps in a GPX file, and what it does not. A GPeeks file is a plain
GPX 1.1 file: there is no format of GPeeks' own, only three elements of its own
in the places GPX has for such things, and a few rules for the standard elements
of a waypoint. Any program that reads GPX reads the file; what it does not know,
it skips.

For ordinary use, save and share the GPX file itself: it carries your waypoints
and route settings. Hidden waypoints are stored in GPeeks extensions that other
programs may discard; hiding a waypoint also loses extra data added to it by
other programs. See [Known issues](known-issues.md) before moving a plan between
tools.

## In short

| What | Where in the file |
| -- | -- |
| A waypoint | `<wpt>`, with `gpeeks:waypoint` in its `<extensions>` |
| A hidden waypoint | `gpeeks:hidden` in the `<extensions>` of `<metadata>` |
| The settings of the route | `gpeeks:settings` in the `<extensions>` of `<metadata>` |
| Heights of the track | `<ele>` of each `<trkpt>`, or of each `<rtept>` in a file without a track, only after Replace Elevation Data or for a file that had none |
| Direction of the track | the order of the `<trkpt>`, or of the `<rtept>` in a file without a track, turned round after Reverse Track |
| What GPeeks works out, and the suggested places of supply | not in the GPX file: `route.gpeeks.json` next to `route.gpx`, see [The route info file](#the-route-info-file) |

## What is not in the file

- **Nothing GPeeks works out.** Kilometre of a waypoint, arrival, buffer,
  stages, climbs, the time estimate, the surface: all of it is worked out again
  from the track at every opening. For a program that wants these numbers,
  GPeeks can write them next to the file: see
  [The route info file](#the-route-info-file).
- **No settings of the app.** Colours, the kind of map, what the map shows, the
  device waypoints are written for, the limit for "off the track" are in the
  app's settings and are the same for every file.
- **No state of the window.** Zoom, selection and undo are gone when the file is
  closed.
- **No OpenStreetMap data.** Surfaces and places of supply are read from the
  extracts on the Mac; only a suggestion taken over becomes a waypoint.
- **No mark of GPeeks on the file.** `creator`, `<time>` and the rest of
  `<metadata>` stay as the file came.

## What GPeeks leaves alone

- The track: points, segments, time stamps, and the extensions of other programs
  (heart rate, power, colours of the line). Only `<ele>` is written, and only in
  the case above.
- In a `<wpt>` that was in the file: `<link>`, `<time>`, other programs'
  extensions, and a `<cmt>` that is not GPeeks' own.
- The layout of the file: indentation, line ends, the digits of numbers that
  were not changed.

Declared encodings supported by the system, including UTF-8, ISO-8859-1,
Windows-1252 and UTF-16, are saved as UTF-8 with a matching XML declaration.
CDATA waypoint names can be renamed. Hidden or transferred waypoints retain
their original XML, including foreign fields. Other compatibility limits are in
[Known issues](known-issues.md).

## A waypoint

```xml
<wpt lat="47.265400" lon="11.392800">
  <ele>574.0</ele>
  <name>CP1 Innsbruck · bis Sa. 12:00 · Pause 30 min</name>
  <cmt>Cut-off 2027-07-24T12:00:00+02:00; Stop 30 min</cmt>
  <desc>stamp at the bar</desc>
  <sym>Generic</sym>
  <type>Generic</type>
  <extensions>
    <gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="checkpoint"
        cutoff="2027-07-24T12:00:00+02:00" stop="30" label=" · bis Sa. 12:00 · Pause 30 min"/>
  </extensions>
</wpt>
```

A waypoint has three layers. The first two are for devices, the third is for
GPeeks, and on reading the third wins.

### The standard elements

| Element | What GPeeks writes | What GPeeks reads |
| -- | -- | -- |
| `lat`, `lon` | the place, six decimals | the place; a waypoint at no place on Earth is left out |
| `<ele>` | the height of the track there, one decimal; none for a waypoint off the track | the height, if between −500 and 9000 m |
| `<name>` | the name, and for the Karoo the cut-off and the stop behind it | the name, without what `label` says was added |
| `<cmt>` | `Cut-off <ISO 8601>; Stop <n> min`, the parts that the waypoint has | cut-off and stop, each only where `gpeeks:waypoint` does not give it |
| `<desc>` | the note | the note |
| `<sym>`, `<type>` | both the same text: the device's name for the kind | the kind, where there is no `gpeeks:waypoint` |

- The name suffix exists because the Karoo shows nothing of an imported waypoint
  but its name. Cut-off first ("bis Sa. 12:00", "by Sat 12:00"), then the stop
  ("Pause 4:00 h", "Pause 30 min"), each led by " · ", in the language of the
  app. For the target "Plain names" there is no suffix.
- A `<cmt>` that is not GPeeks' own text is somebody else's comment and stays as
  it is.
- Waypoints stand before the first `<trk>` or `<rte>`, in the order of the
  waypoints in the app, with the children in the order of the GPX schema.

### `gpeeks:waypoint`

| Attribute | Value | Meaning |
| -- | -- | -- |
| `kind` | one of the kinds below | what the waypoint is; always written |
| `cutoff` | ISO 8601 with offset, no fractions of a second | the latest time to be through |
| `stop` | whole minutes, above 0 | the planned stay |
| `stage` | `true` or `false` | whether a stage ends here; left out where the kind decides (`checkpoint`, `food`, `lodging`, `camping`, `ferry` and `transport` end one) |
| `sym` | text | the symbol the waypoint came with from another program |
| `label` | text | exactly what was added to `<name>`, with the leading " · "; taken off the name on reading |
| `hidden` | `true` | the waypoint is hidden; only with "All, the hidden ones too", see below |

Only `kind` is always there; each of the others is left out when it has nothing
to say. A cut-off is written with the offset of the time zone the track is in.

Reading is forgiving: a `kind` GPeeks does not know, or a `<wpt>` without the
element, gets its kind from `<sym>`, `<type>` and the name (`WaypointMapping`).
A `cutoff` that is no such time and a `stop` that is no number above 0 count as
not there. A `label` the name does not end with is ignored.

### The kinds

| `kind` | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
| -- | -- | -- |
| `food` | Food | Food |
| `water` | Water | Water |
| `shop` | Food | Convenience Store |
| `toilet` | Generic | Restroom |
| `lodging` | Lodging | Lodging |
| `camping` | Camping | Campground |
| `checkpoint` | Generic | Control |
| `summit` | Summit | Summit |
| `danger` | Danger | Danger |
| `parking` | Parking | Parking |
| `ferry` | Generic | Ferry |
| `transport` | Generic | Ground Transportation |
| `fuel` | Food | Gas Station |
| `other` | Generic | Generic |

Which of the two columns is written is a setting of the app ("Waypoints for the
device"), not of the file. Why the Karoo gets these and no others is in
[Hammerhead Karoo: waypoint types](karoo-poi-types.md).

## A hidden waypoint

A device shows every `<wpt>` of a file, and GPX has nothing to switch one off.
So a hidden waypoint is no `<wpt>`:

```xml
<metadata>
  <extensions>
    <gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" lat="47.265400" lon="11.392800" ele="574.0"
        name="Hotel Post" desc="back entrance" kind="lodging" stop="240"/>
  </extensions>
</metadata>
```

- `lat`, `lon`, `name` and `kind` are always written. Without a place on Earth
  in `lat` and `lon` the element is skipped on reading.
- `ele` and `desc` stand for `<ele>` and `<desc>`.
- Optional `xml` is the original `<wpt>` text encoded as UTF-8 Base64, including
  inherited namespace declarations. It preserves links, time stamps and foreign
  extensions while hidden. When shown again, this original is patched with the
  current GPeeks fields. Treat it as opaque data; it is not shown on a device.
- `cutoff`, `stop`, `stage` and `sym` are as in `gpeeks:waypoint`. `stage` is
  kept and counts again once the waypoint is shown.
- The name is the plain one: there is no suffix, no `label` and no `<cmt>`.
- One element for each hidden waypoint. A line break in an attribute is written
  as `&#10;`, a tab as `&#9;`.

With the app's setting "All, the hidden ones too" a hidden waypoint is a `<wpt>`
like the others, with `hidden="true"` in its `gpeeks:waypoint`, and devices show
it. GPeeks reads both forms and writes the one its setting says.

## The settings of the route

```xml
<metadata>
  <extensions>
    <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
        daynight="true" cutoff="2027-07-24T12:00:00+02:00" sport="cycling" power="150" mass="90"
        bike="gravel" maxspeed="45" pause="5" fatigue="1" offset="-1"/>
  </extensions>
</metadata>
```

A route on foot has the speed on the flat in place of what is about the bike:

```xml
<gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
    daynight="true" sport="hiking" flatspeed="4.5" climbrate="300" pause="10" fatigue="1"/>
```

| Attribute | Value | Meaning |
| -- | -- | -- |
| `start` | ISO 8601 with offset | the planned start; left out when there is none |
| `daynight` | `true` or `false` | whether day and night are shaded in the profile; `true` only with a start |
| `cutoff` | ISO 8601 with offset | when the finish closes; left out when there is none. It needs no start; moving the start in GPeeks to another day moves it by as many days, a time on the same day not at all. No device sees it: it is not a waypoint |
| `sport` | `cycling`, `hiking`, `running` | what the route is for: it says which model the time estimate uses and which of the attributes below the element has |
| `power` | watts, at least 1 | cycling: average power while riding, at the start of the ride |
| `mass` | kg, at least 1 | cycling: rider, bike and luggage together |
| `bike` | `road`, `gravel`, `loaded`, `mountain` | cycling: sets air drag and rolling resistance |
| `maxspeed` | km/h, at least 1 | cycling: the fastest the rider lets the bike run downhill |
| `flatspeed` | km/h, at least 0.1 | hiking and running: the speed on flat, firm ground, at the start. In km/h for running too, where GPeeks shows and takes it as a pace: 5:30 min/km is `10.909` |
| `climbrate` | metres, at least 1 | hiking and running: the most height gained in an hour, at the start; a limit for steep stretches, not an average |
| `pause` | minutes, 0 or more | stopped per hour in motion |
| `fatigue` | per cent, 0 or more | lost per hour in motion: of the starting power on a bike, of the starting speed on foot |
| `offset` | km/h, may be negative | added to the speed on every stretch; left out when 0 |

- One element for each file. `sport`, `daynight` and the attributes of the sport
  are always written, but for `start`, `cutoff` and `offset`; a number without a
  fraction is written without one.
- The element has the numbers of its sport only. A route for a bike has no
  `flatspeed` and no `climbrate`, one on foot has no `power`, `mass`, `bike` or
  `maxspeed`; where one is there all the same, it is not read. A route switched
  to another sport in GPeeks starts from what was last used for that sport.
- An element without `sport`, or with one GPeeks does not know, is of a route
  for a bike.
- An attribute of the estimate that is missing, or whose value is out of its
  range, is filled with what was last used in the app for that sport. Without
  `start` the file has no start.
- A `start` or `cutoff` that cannot be read, a time without its offset among
  them, counts as none. GPeeks says so, with the text, and saving leaves it out;
  the same for the `cutoff` of a waypoint.
- What the numbers do is in [Time estimate](time-estimate.md).

## Heights

GPeeks writes `<ele>` into the track only when heights were fetched: for a file
that had none, or with Edit > Replace Elevation Data…. They are ordinary GPX;
nothing in the file says where they came from.

## The route info file

Not in the GPX file either: what GPeeks works out for the route. With the
setting "Write the route's figures to a file for AI agents" (Settings › General
› Saving, off by default), `route.gpx` gets `route.gpeeks.json`. It is meant for
an assistant with the skill in `Contrib/Skills/gpeeks`, which reads the GPX file
for what the athlete set and this file for what follows from it: when the
athlete is where, where it is dark, how much of a stage is covered at night,
which climbs fall into the night, whether a cut-off is reached.

GPeeks writes the file when the route is opened, after each save, when it takes
over a GPX file another program changed, and when what it works out changes (the
surface or the places of supply found, the time zone, a setting of the app). It
writes it only while the window shows what the GPX file holds: with changes not
yet saved, the file waits for the save. GPeeks only writes this file and never
reads it.

```json
{
"track": "route.gpx",
"sha256": "4f1c…",
"time_zone": "Europe/Berlin",
"settings": {"start": "2027-07-23T06:00:00+02:00", "daynight": true, "sport": "cycling", "power": 150, "mass": 90, "bike": "gravel", "maxspeed": 45, "pause": 5, "fatigue": 1},
"surface_known": true,
"totals": {"km": 612.40, "ascent_m": 7840, "descent_m": 7810, "min_ele_m": 112, "max_ele_m": 2310, "moving_s": 101520, "breaks_s": 8460, "stops_s": 14400, "elapsed_s": 124380, "finish": "2027-07-24T16:33:00+02:00", "night_moving_s": 25740},
"profile": [
{"km": 0.00, "ele_m": 540, "moving_s": 0},
{"km": 1.00, "ele_m": 548, "moving_s": 141}
],
"waypoints": [
{"name": "CP1 Bormio", "kind": "checkpoint", "lat": 46.467000, "lon": 10.370000, "km": 212.30, "ends_stage": true, "elapsed_s": 41820, "arrival": "2027-07-23T17:37:00+02:00", "stop_s": 3600, "departure": "2027-07-23T18:37:00+02:00", "cutoff": "2027-07-23T22:00:00+02:00", "reserve_s": 15780, "reserve": "ok"}
],
"stages": [
{"end": "CP1 Bormio", "from_km": 0.00, "to_km": 212.30, "ascent_m": 3120, "descent_m": 2890, "moving_s": 36400, "night_moving_s": 0, "elapsed_s": 41820, "arrival": "2027-07-23T17:37:00+02:00"}
],
"climbs": [
{"number": 1, "from_km": 98.20, "to_km": 119.80, "gain_m": 1530, "grade": 7.1, "max_grade": 11.4, "category": 0, "moving_s": 7920, "at_start": "2027-07-23T12:05:00+02:00", "at_end": "2027-07-23T14:17:00+02:00"}
],
"descents": [],
"dark": [
{"kind": "twilight", "from_km": 301.10, "to_km": 309.90, "at_start": "2027-07-23T21:12:00+02:00", "at_end": "2027-07-23T21:47:00+02:00"},
{"kind": "night", "from_km": 309.90, "to_km": 455.00, "at_start": "2027-07-23T21:47:00+02:00", "at_end": "2027-07-24T05:31:00+02:00"}
],
"sun": [
{"event": "sunset", "km": 301.10, "time": "2027-07-23T21:12:00+02:00"}
],
"surface": [
{"kind": "asphalt", "from_km": 0.00, "to_km": 41.70}
],
"supply": {"kinds": ["water", "shop", "fuel"], "reach_m": 300, "places": [
{"km": 41.87, "offset_m": 35, "kind": "shop", "name": "Spar", "lat": 47.265400, "lon": 11.392800, "rank": 4, "hours": "Mo-Sa 07:00-19:00", "arrival": "2027-07-23T07:52:00+02:00", "open": true, "osm": "node/123456"}
]}
}
```

Every list has one entry on each line, in route order. Distances are in
kilometres along the track (`km`, `from_km`, `to_km`), heights and detours in
metres (`_m`), durations in seconds (`_s`), whatever units the app shows. Times
of day carry the offset of the track's time zone. A key whose value is unknown
is left out: without a start there is no time of day anywhere and no `dark` and
`sun`, without heights no time estimate.

| Key | Meaning |
| -- | -- |
| `track`, `sha256` | the GPX file the numbers belong to, and the SHA-256 of its bytes when this file was written: when it differs from the file on disk, the numbers are of an older state |
| `time_zone` | the time zone at the start of the track, which times of day are given in |
| `settings` | what the estimate ran on, with the names of `gpeeks:settings`: those of the file, or where it has none those GPeeks took for it |
| `surface_known` | whether the surface was found; if not, the estimate takes asphalt everywhere |
| `surface_hint` | only when the surface is not known: why, and what the user can do in GPeeks to have it |
| `totals` | the whole route: length, ascent, descent, lowest and highest point; moving time, breaks, planned stops, time since the start at the finish, the finish as a time of day, and moving time at night; with a cut-off at the finish `cutoff`, and with a start `reserve_s` and `reserve` as at a waypoint |
| `profile` | every kilometre and the finish: height, and the moving time from the start |
| `waypoints` | every waypoint, those off the track last: `off_track` instead of `km`; `hidden`; `ends_stage`; `elapsed_s` and `arrival` on getting there, `stop_s` and `departure` where it has a stop; `cutoff`, with `reserve_s` and `reserve` (`ok`, `tight`, `late`) |
| `stages` | as the table of stages: where each ends (a waypoint's name, or `finish`), its ascent and descent, moving time, moving time at night, and the time on getting to its end |
| `climbs`, `descents` | as the list of climbs: `grade` is the average, `category` 4 to 1 or 0 for hors catégorie, `same_as` the number of the first time over the same road; with the moving time and the times of day at its foot and its end |
| `dark` | the parts of the track covered in `twilight` (sun between −0.833° and −6°) or at `night` (below −6°); daylight is the rest |
| `sun` | every `sunset` and `sunrise` on the way, at a stop too |
| `surface` | the surface along the track, where it was found: `asphalt`, `cobbles`, `compacted`, `gravel`, `dirt`, `unknown` |
| `supply` | only while supply points are suggested: the kinds and the distance from the track chosen, and the places on show, as below |

A place of supply:

| Key | Meaning |
| -- | -- |
| `km` | kilometres along the track to the point nearest to the place |
| `offset_m` | metres from that point to the place |
| `kind` | one of the kinds chosen |
| `name` | left out where OpenStreetMap has none |
| `rank` | 1 to 4, how much there is to get |
| `hours` | OpenStreetMap's `opening_hours`, as written there; left out when unknown |
| `arrival`, `open` | when the athlete is there by the estimate, and whether it is open then; only with a start, and `open` only where the hours say |
| `osm` | the object in OpenStreetMap: `https://www.openstreetmap.org/<osm>` |

### Working the times out anew

The times follow from the moving time by the rule of
[Times of day, daylight and stages](times-and-daylight.md):

```text
elapsed = moving time · (1 + pause / 60) + planned stops before this place
```

`moving_s` is that of `profile` at the place, read between the two kilometres
around it; `pause` is that of `settings`, in minutes per hour; a stop counts
from its waypoint on, not at it. The arrival is the start plus `elapsed`. So a
program that changes stops or the breaks per hour can work out every time itself
without GPeeks. What changes the moving time (power, weight, bike, the speed on
foot, the track) needs GPeeks to work it out again; so do `dark` and `sun`,
which move with every change of time.

The file holds OpenStreetMap data (the surface and the places): see
[External services](external-services.md) for the credit it needs.

## The namespace

GPeeks' own elements are in the namespace `urn:gpeeks:gpx:1`. GPeeks writes them
with the prefix `gpeeks` and declares the namespace on each element itself, not
on `<gpx>`, so that an element can be copied or removed without touching the
rest of the file.

- All three elements are empty: everything is in attributes, and the element is
  closed with `/>` on one line.
- On reading and writing, an element is GPeeks' own only when its prefix is
  declared on that element with the namespace above. The prefix need not be
  `gpeeks`; an unrelated attribute merely containing the namespace does not
  count. `waypoint` must be a direct child of the waypoint's `<extensions>`;
  `settings` and `hidden` must be direct children of `<metadata><extensions>`.
  Lookalikes nested inside a foreign element are not GPeeks data.
- An attribute GPeeks does not know is skipped on reading and is gone after the
  next save: the elements are written anew each time.
- There is no schema (XSD) for the namespace and no `xsi:schemaLocation` for it.
  The `1` in the name is the version; it changes if an attribute ever changes
  its meaning.

## Implementation and maintenance

How the file is read and written, step by step, is in
[Reading and writing the GPX file](reading-and-writing-gpx.md). The same format
is described for users, with the two scripts that write it, in
`Contrib/Skills/gpeeks/SKILL.md`. A change to the format is a change there too.
