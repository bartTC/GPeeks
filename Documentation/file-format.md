---
summary: >-
  How GPeeks stores a plan in a GPX file: its waypoints, settings, notes and
  surface matches, and the compatibility levels a file declares.
---

# The GPeeks file format

GPeeks stores a plan in a GPX 1.1 file. Six extensions describe the plan. A
separate declaration records the minimum support needed to read or change that
plan. Other GPX readers can ignore these extensions.

For ordinary use, the GPX file itself is what to save and share: it carries the
waypoints, route settings, notes and any known surface matches. Hidden waypoints
are stored in GPeeks extensions that other programs may discard. A program that
discards them also discards the original waypoint data GPeeks keeps for them:
links, time stamps and other programs’ extensions.
[Known issues](known-issues.md) lists what matters before a plan is moved
between tools.

## In short

**What**

: **Where in the file**

A waypoint

: `<wpt>`, with `gpeeks:waypoint` in its `<extensions>`

A hidden waypoint

: `gpeeks:hidden` in the `<extensions>` of `<metadata>`

The settings of the route

: `gpeeks:settings` in the `<extensions>` of `<metadata>`

The notes on the route

: `gpeeks:notes` in the `<extensions>` of `<metadata>`

The title of the route

: `<name>` of the track or route and of `<metadata>`, and whole in
`gpeeks:title` in the `<extensions>` of `<metadata>`

The matched surface along the route

: `gpeeks:surface` in the `<extensions>` of `<metadata>`

The minimum reader and writer levels

: `gpeeks:compatibility` in the `<extensions>` of `<metadata>`

Heights of the track

: `<ele>` of each `<trkpt>`, or of each `<rtept>` in a file without a track,
only after Replace Elevation Data or for a file that had none

Direction of the track

: the order of the `<trkpt>`, or of the `<rtept>` in a file without a track,
turned round after Reverse Track

Calculated times, climbs and suggested places of supply

: in no file: see [What is not in the file](#what-is-not-in-the-file)

## What is not in the file

- **Calculated times and distances.** On opening, GPeeks recalculates the
  distance of each waypoint that has no stored one, and from these the arrivals,
  the reserves before the cut-offs, the stages, the climbs and the time
  estimate. An assistant can request these results from the
  [MCP server](mcp-server.md).
- **No settings of the app.** Colours, the selected map, what the map shows and
  the limit for "off the track" are in the app's settings and are the same for
  every file.
- **No state of the window.** Zoom, selection and undo are gone when the file is
  closed.
- **Regional maps and individual ways.** Only the surface classes travel with
  the plan. A suggested place of supply enters the file when it becomes a
  waypoint.

## What GPeeks leaves alone

- The original `creator` and the time in `<metadata>`.
- The track: points, segments, time stamps, and the extensions of other programs
  (heart rate, power, colours of the line). Only `<ele>` is written, and only in
  the case above.
- In a `<wpt>` that was in the file: `<link>`, `<time>`, other programs'
  extensions, and a `<cmt>` that is not GPeeks' own.
- The layout of the file: indentation, line ends, the digits of numbers that
  were not changed.

A file in an encoding that the system knows by the name in its XML declaration,
such as UTF-8, ISO-8859-1, Windows-1252 or UTF-16, is saved as UTF-8, with
`encoding="UTF-8"` in the declaration. A waypoint name in a CDATA section, which
XML reads as plain text, can be renamed like any other. Hidden waypoints, and
waypoints that Replace Track transfers to another file, retain their original
XML, including foreign fields. Other compatibility limits are in
[Known issues](known-issues.md).

## A waypoint

```xml
<wpt lat="47.265400" lon="11.392800">
  <ele>574.0</ele>
  <name>CP1 Innsbruck</name>
  <cmt>Cut-off 2027-07-24T12:00:00+02:00; Stop 30 min</cmt>
  <desc>by Sat 12:00 · Stop 30 min
stamp at the bar</desc>
  <sym>Generic</sym>
  <type>Generic</type>
  <extensions>
    <gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="checkpoint" name="CP1 Innsbruck"
        cutoff="2027-07-24T12:00:00+02:00" stop="30" desc="stamp at the bar"/>
  </extensions>
</wpt>
```

A waypoint has three layers. The first two are for devices, the third is for
GPeeks, and on reading the third wins.

### The standard elements

| Element           | What GPeeks writes                                                            | What GPeeks reads                                                    |
| ----------------- | ----------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| `lat`, `lon`      | the place, six decimals                                                       | the place; a waypoint at no place on Earth is left out               |
| `<ele>`           | the height of the track there, one decimal; none for a waypoint off the track | the height, if between −500 and 9000 m                               |
| `<name>`          | the full name                                                                 | the name, as in [Original names](#original-names)                    |
| `<cmt>`           | `Cut-off <ISO 8601>; Stop <n> min`, the parts that the waypoint has           | cut-off and stop, each only where `gpeeks:waypoint` does not give it |
| `<desc>`          | the note with any Karoo times first                                           | the note when the extension has no `desc` attribute                  |
| `<sym>`, `<type>` | both the same text: the device's name for the kind                            | the kind, where there is no `gpeeks:waypoint`                        |

- For the Karoo, the first line of `<desc>` gives the cut-off, the planned stop
  or both as plain text. The note starts on the next line. Without times, or for
  other profiles, the description contains only the note.
- A `<cmt>` that is not GPeeks' own text is somebody else's comment and stays as
  it is.
- Waypoints stand before the first `<trk>` or `<rte>`, in the order of the
  waypoints in the app, with the children in the order of the GPX schema.

### `gpeeks:waypoint`

| Attribute  | Value                                          | Meaning                                                                                                                                  |
| ---------- | ---------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `kind`     | one of the kinds below                         | what the waypoint is; always written                                                                                                     |
| `name`     | text                                           | the whole name, without `label`; see [Original names](#original-names)                                                                   |
| `distance` | metres from the start, two decimal places      | the selected position on the route, including the intended pass on a repeated road                                                       |
| `cutoff`   | ISO 8601 with offset, no fractions of a second | the latest time to be through                                                                                                            |
| `stop`     | whole minutes, above 0                         | the planned stay                                                                                                                         |
| `stage`    | `true` or `false`                              | whether a stage ends here; left out where the kind decides (`checkpoint`, `food`, `lodging`, `camping`, `ferry` and `transport` end one) |
| `sym`      | text                                           | the symbol the waypoint came with from another program                                                                                   |
| `desc`     | text                                           | the original waypoint note, including line breaks, without device-specific text                                                          |
| `label`    | text                                           | the suffix added to `<name>` in older files, including its leading " · "                                                                 |
| `hidden`   | `true`                                         | the waypoint is hidden; only with `includehidden`, see below                                                                             |

GPeeks writes `kind` and `desc` for every `gpeeks:waypoint` and `name` for every
waypoint that has one. A cut-off includes the UTC offset of the route’s time
zone, the one at the first point of the track (see
[The time zone](times-and-daylight.md#the-time-zone)).

Reading is forgiving: a `kind` GPeeks does not know, or a `<wpt>` without the
element, gets its kind from `<sym>`, `<type>` and the name (`WaypointMapping`).
A `cutoff` that is no such time and a `stop` that is no number above 0 count as
not there. A `label` the name does not end with is ignored.

### Waypoint notes

GPeeks and Companion read the original note from the `desc` attribute of
`gpeeks:waypoint`. An explicit `desc=""` keeps the note empty, even when
`<desc>` contains times or text added by another program. This prevents a
planned stop from appearing twice on the next export.

Only a missing attribute makes the GPX description the note. This covers files
from other programs and GPeeks 1.0 to 1.2. The next save stores that note in the
extension.

The Karoo profile warns if a [name](hammerhead-karoo.md#names) contains a line
break or exceeds 50 characters. It estimates three lines of 25 characters each
for the entire [description](hammerhead-karoo.md#notes), including times and
spaces. Each explicit line break starts a new line. The GPX keeps the full text.

### Original names

A device, a service or another program can cut a name or drop it. GPeeks
therefore keeps each waypoint name in `name` of `gpeeks:waypoint`, and the title
of the route in an element of its own:

```xml
<gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes 2027</gpeeks:title>
```

On reading, the `<name>` in the file is compared with the original, for a
waypoint with `label` behind it. Spaces at both ends do not count. For a
waypoint with `name="Harbour Market"` and `label=" · Stop 10 min"`:

| `<name>` in the file                 | What it is                             | Name of the waypoint |
| ------------------------------------ | -------------------------------------- | -------------------- |
| `Harbour Market · Stop 10 min`       | unchanged                              | Harbour Market       |
| `Harbour Market · St`, `Harbour Mar` | cut: the beginning of what was written | Harbour Market       |
| none, or an empty one                | dropped                                | Harbour Market       |
| `Fish Market · Stop 10 min`          | changed in another program             | Fish Market          |

- The next save writes the restored name into `<name>` again. Opening alone
  changes nothing in the file.
- A name changed in another program to its own beginning looks like a cut one:
  see [Known issues](known-issues.md#names-shortened-in-another-program).
- The title is compared with the `<name>` that
  [names the track](reading-and-writing-gpx.md#the-name-of-the-track). A file
  without any has no `gpeeks:title` either: GPeeks then shows the name of the
  file, which can change. Of several `gpeeks:title` the first is read.
- Without `name` or `gpeeks:title`, as in a file from GPeeks 1.1 or older,
  `<name>` counts as it stands, without `label`.
- The originals are only there while the extensions are. A service that writes a
  new GPX without them has discarded the whole names too.
- They need no higher level of [compatibility](#file-compatibility): `<name>`
  has the whole name as well when GPeeks saves. GPeeks 1.1 discards `name` on
  saving and preserves `gpeeks:title`.

### A selected position along the track

A GPX `<wpt>` identifies a place. A distance chosen along the track also
identifies the intended visit. For example, a route passes a shop at km 1 and
km 5. With `distance="5000.00"`, a 20-minute stop at the shop delays arrival at
km 6 but leaves arrival at km 3 unchanged.

The Mac and Companion check the distance against the current track before
sorting waypoints. The distance must be a finite, nonnegative decimal number.
The check allows for rounding to centimetres and coordinates to six decimals.

1. A recorded point within 0.005 m of the saved distance and 0.1 m of the
   waypoint supplies its exact distance. Both limits are inclusive. At a gap,
   the two ends share a distance, so either can match.
2. Otherwise, a distance within the track length gives a position by linear
   interpolation of latitude and longitude between adjacent points. The position
   must lie within 0.1 m of the waypoint, inclusive.
3. A missing, invalid or mismatched distance falls back to the
   [nearest recorded point](distance-and-climbs.md#waypoints-along-the-track).
   The first point wins a tie.

The Mac writes `distance` for selected positions, including hidden waypoints. A
position inferred from coordinates alone is not written with a `distance`.
Reversing the track changes a selected distance to the track length minus that
distance. Replacing the track checks the position again. A different route that
visits the same coordinates at the same distance can still pass the check.

### The kinds

| `kind`       | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
| ------------ | ---------------------- | ---------------------- |
| `food`       | Food                   | Food                   |
| `water`      | Water                  | Water                  |
| `shop`       | Food                   | Convenience Store      |
| `toilet`     | Generic                | Restroom               |
| `lodging`    | Lodging                | Lodging                |
| `camping`    | Camping                | Campground             |
| `checkpoint` | Generic                | Control                |
| `summit`     | Summit                 | Summit                 |
| `danger`     | Danger                 | Danger                 |
| `parking`    | Parking                | Parking                |
| `ferry`      | Generic                | Ferry                  |
| `transport`  | Generic                | Ground Transportation  |
| `fuel`       | Food                   | Gas Station            |
| `other`      | Generic                | Generic                |

The `profile` in [the settings of the route](#the-settings-of-the-route) chooses
the column: `hammerhead_karoo` the first, `generic` and `garmin_edge_1050` the
second. For the Garmin Edge the types of its own are in
[the FIT course](#the-fit-course-for-a-garmin-edge).
[Hammerhead Karoo](hammerhead-karoo.md#types-and-symbols) shows which GPX types
appear on the Dashboard map. [Garmin Edge](garmin-edge.md#types-and-symbols)
shows which plain names Garmin Connect recognises on import.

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
- `distance`, `cutoff`, `stop`, `stage` and `sym` are as in `gpeeks:waypoint`.
  `stage` is kept and counts again once the waypoint is shown.
- The name is the plain one: there is no `label` or `<cmt>`.
- One element for each hidden waypoint. A line break in an attribute is written
  as `&#10;`, a tab as `&#9;`.

With `includehidden="true"` in
[the settings of the route](#the-settings-of-the-route) a hidden waypoint is a
`<wpt>` like the others, and `gpeeks:waypoint` in its `<extensions>` has
`hidden="true"`. GPX itself has no such attribute: devices show the waypoint,
and only GPeeks and Companion hide it. GPeeks reads both forms and writes the
one the settings say.

## The settings of the route

```xml
<metadata>
  <extensions>
    <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
        daynight="true" cutoff="2027-07-24T12:00:00+02:00" sport="cycling" power="150" mass="90"
        bike="gravel" maxspeed="45" pause="5" fatigue="1" offset="-1"
        profile="hammerhead_karoo"/>
  </extensions>
</metadata>
```

A route on foot has the speed on the flat in place of what is about the bike:

```xml
<gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
    daynight="true" sport="hiking" flatspeed="4.5" climbrate="300" pause="10" fatigue="1"
    profile="generic"/>
```

| Attribute       | Value                                             | Meaning                                                                                                                                                                                                                                                       |
| --------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `start`         | ISO 8601 with offset                              | the planned start; left out when there is none                                                                                                                                                                                                                |
| `daynight`      | `true` or `false`                                 | whether day and night are shaded in the profile; `true` only with a start                                                                                                                                                                                     |
| `cutoff`        | ISO 8601 with offset                              | when the finish closes; left out when there is none. It needs no start; when the start is moved in GPeeks to another day, the cut-off moves by as many days; a change of time within the same day leaves it as it is. No device sees it: it is not a waypoint |
| `sport`         | `cycling`, `hiking`, `running`                    | what the route is for: it says which model the time estimate uses and which of the attributes below the element has                                                                                                                                           |
| `power`         | watts, at least 1                                 | cycling: average power while riding at the start; fatigue lowers it over the ride, to 60 % of it at the lowest                                                                                                                                                |
| `mass`          | kg, at least 1                                    | cycling: rider, bike and luggage together                                                                                                                                                                                                                     |
| `bike`          | `road`, `gravel`, `loaded`, `mountain`            | cycling: sets air drag and rolling resistance                                                                                                                                                                                                                 |
| `maxspeed`      | km/h, at least 1                                  | cycling: the fastest the rider lets the bike run downhill                                                                                                                                                                                                     |
| `flatspeed`     | km/h, at least 0.1                                | hiking and running: the speed on flat, firm ground at the start, lowered by fatigue. In km/h for running too, where GPeeks shows and takes it as a pace: 5:30 min/km is `10.909`                                                                              |
| `climbrate`     | metres, at least 1                                | hiking and running: the most height gained in an hour at the start, lowered by fatigue with the speed; a limit for steep stretches, not an average                                                                                                            |
| `pause`         | minutes, 0 or more                                | stopped per hour in motion                                                                                                                                                                                                                                    |
| `fatigue`       | per cent, 0 or more                               | lost per hour in motion: of the starting power on a bike, of the starting speed and height limit on foot. Never more than 40 % of the start is lost                                                                                                           |
| `offset`        | km/h, may be negative                             | added to the speed on every stretch; left out when 0                                                                                                                                                                                                          |
| `profile`       | `generic`, `hammerhead_karoo`, `garmin_edge_1050` | the device the waypoints are written for: it chooses their `<sym>` and `<type>` in [The kinds](#the-kinds) and whether the cut-off and stop precede the note                                                                                                  |
| `includehidden` | `true`                                            | hidden waypoints are written as `<wpt>` too, so that the device shows them; left out otherwise, see [A hidden waypoint](#a-hidden-waypoint)                                                                                                                   |

- One element for each file. `sport`, `daynight`, `profile` and the attributes
  of the sport are always written. `start`, `cutoff` and `offset` are left out
  when they have no value, and a number without a fraction is written without
  one.
- The element has the numbers of its sport only. A route for a bike has no
  `flatspeed` and no `climbrate`, one on foot has no `power`, `mass`, `bike` or
  `maxspeed`; where one is there all the same, it is not read. A route switched
  to another sport in GPeeks starts from what was last used for that sport.
- An element without `sport`, or with one GPeeks does not know, is of a route
  for a bike.
- An attribute of the estimate that is missing, or whose value is out of its
  range, is filled with what was last used in the app for that sport, or, before
  the app has a value for it, with the starting value in
  [Settings of the estimate](time-estimate.md#settings-of-the-estimate). Without
  `start` the file has no start.
- A `start` or `cutoff` that cannot be read, a time without its offset among
  them, counts as none. GPeeks reports the value it could not read, and saving
  leaves it out; the same for the `cutoff` of a waypoint.
- A file without `profile`, which every file saved by GPeeks 1.1 or earlier is,
  takes as its profile the device last chosen in the app, at first the
  Hammerhead Karoo, and as `includehidden` the choice for hidden waypoints last
  made in the app, at first without the hidden ones. `includehidden` is read
  only beside a `profile`. Opening changes nothing in the file: both are written
  with the next save.
- A `profile` that GPeeks does not know is read as `generic`.
- What the numbers do is in [Time estimate](time-estimate.md).

## The notes on the route

```xml
<metadata>
  <extensions>
    <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at Altefähr: the last one leaves at 18:30.
Tyres 40 mm &amp; mudguards, lights charged</gpeeks:notes>
  </extensions>
</metadata>
```

What the athlete has written down about the route as a whole: plain text, which
GPeeks shows in the side panel and puts into the route plan.

- The text is the content of the element, with its line breaks as they are and
  `&`, `<` and `>` escaped; a carriage return is written as `&#13;`. The element
  has no attribute but its namespace.
- It is plain text: nothing in it is formatting to GPeeks, which shows it as it
  was typed.
- One element for each file, left out when there are no notes: a text of nothing
  but spaces and line breaks is none. Of several in a file the first is read.
- No device shows the notes: a device does not read the element.
- It is not the `<desc>` of `<metadata>`. That is the description another
  program gave the file, and it stays as it is; why the notes are kept apart
  from it is in
  [Decisions](decisions.md#route-notes-preserve-the-original-description).

## Saved surface

A single optional `gpeeks:surface` records the [matched ground](surface.md) in
metres along the track. GPeeks joins adjacent stretches of the same class and
rounds each boundary to the nearest metre, with halves rounded up.

```xml
<gpeeks:surface xmlns:gpeeks="urn:gpeeks:gpx:1" unit="m" track="edab355d">
  <gpeeks:span from="0" to="100" kind="asphalt"/>
  <gpeeks:span from="100" to="200" kind="dirt"/>
</gpeeks:surface>
```

For example, two track segments of 100.075 m each give 200.15 m in total. The
gap between them adds no distance. The calculation uses two equal stretches.
Their midpoints at about 50 m and 150 m give Asphalt and Dirt. Each span
includes `from` and excludes `to`. A midpoint on a boundary takes the next
class. The last stretch supplies the class at the finish.

- `unit` must be `m`. There must be 1 to 20,000 direct `span` children with no
  child elements. Each boundary has 1 to 15 ASCII decimal digits. The first span
  starts at zero. Each span has positive length and starts at the previous end.
  The final end must equal the rounded track length, at least 1 m.
- `kind` is `asphalt`, `compacted`, `gravel`, `cobbles`, `dirt` or `unknown`.
  Each calculation stretch takes the class at its midpoint. The number of
  stretches is the distance in metres divided by 100, rounded down and limited
  to 1 through 20,000.
- `track` is an eight-digit lowercase hexadecimal checksum. Starting at
  2166136261, process each nonempty segment in route order. Take its point
  count, then the latitude and longitude of each point in order, leaving out one
  without a valid latitude and longitude. Convert each coordinate to
  `floor(degrees × 1,000,000 + 0.5)`. For each count or coordinate, XOR the
  current value with the low 32 bits of that integer (two’s complement for a
  negative one), multiply by 16777619 and keep the low 32 bits. Heights do not
  enter the checksum. Small coordinate changes or a checksum collision can go
  undetected.

Duplicate blocks, invalid spans, a different checksum, zero distance or only
unknown matches leave the track without a saved surface. The rest of a
well-formed GPX remains usable. Surface data alone requires only level 1. GPeeks
1.0 ignores the matches and can produce a different estimate. It preserves the
block when editing settings or waypoints.

## Heights

GPeeks writes `<ele>` into the track only when heights were fetched: for a file
that had none, or with Edit > Replace Elevation Data…. They are ordinary GPX;
nothing in the file says where they came from.

## The FIT course for a Garmin Edge

For the `profile` `garmin_edge_1050`, Export for Device writes two files of one
name: the GPX file, and a FIT course for the device. The course is a copy.
GPeeks does not open it, and the plan stays in the GPX file.
[Garmin Edge](garmin-edge.md) says what Garmin Connect keeps of each file.

| From the plan              | FIT message       | Fields                                                                 |
| -------------------------- | ----------------- | ---------------------------------------------------------------------- |
| Name of the route, sport   | Course (31)       | `name`, `sport`                                                        |
| Cut-off at the finish      | Course (31)       | field 9, in milliseconds from the planned start                        |
| A track point              | Record (20)       | position, `altitude`, `distance`, `timestamp`                          |
| A waypoint                 | Course Point (32) | `name`, `type`, position, and `distance` and `timestamp` of its record |
| Planned stop of a waypoint | Course Point (32) | field 15, in milliseconds                                              |
| Cut-off of a waypoint      | Course Point (32) | field 13, in milliseconds from the planned start                       |

- **Times.** FIT wants a time on every record. It is the planned start plus the
  [time estimate](time-estimate.md) up to that track point, and at least a
  second after the record before it. Without a planned start the times count
  from the moment of the export.
- **Cut-offs.** The course has no times of day: a cut-off is the time from the
  planned start to it. A cut-off is left out of the course when the route has no
  planned start, and when it is not after the start. It stays in the GPX file.
- **Waypoints.** A waypoint is at the record nearest to its place along the
  track, which is how the course says at which pass of a place it stands. The
  name is written in full. A waypoint without a place along the track is at the
  track point nearest to it. A hidden waypoint is in the course only with
  `includehidden`. The notes are not in the course.
- **Types.** Each kind has the course point type that Garmin Connect exported
  for it: its name is in the next-to-last column of
  [Types and symbols](garmin-edge.md#types-and-symbols), and its number in the
  last one. A ferry is written as Transport, and parking, a gas station and any
  other waypoint as Generic.
- **Track.** A track of several segments is one line in the course.

## File compatibility

The Mac app and the skill (the GPeeks skill in `Contrib/Skills/gpeeks/`, which
edits a file for an assistant without the app) record two minimum levels each
time they save a GPX. The reader level covers understanding the plan. The writer
level covers preserving it through an edit. The Mac app, the skill and Companion
all support levels 1 and 2 for both. Companion reads a file at any writer level,
since it keeps the original bytes of the file and stores its own edits apart
from them.

A selected waypoint distance requires reader and writer level 2. A reader that
ignores the distance could assign a stop to the wrong visit. A writer that
discards it could change the plan on the next save. A plan with no selected
positions needs only level 1. GPeeks 1.0 predates the compatibility check and
can lose the selection on save.

```xml
<gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1"
  createdWith="1.3" minReader="1" minWriter="1"/>
```

In this example, a reader at level 1 can open a plan saved by GPeeks 1.3.
`createdWith` identifies the last GPeeks release or skill that wrote the file,
for example `GPeeks skill 6`. It is informational and can be absent. The GPX
version and the original `creator` stay unchanged.

| minReader                        | minWriter      | Mac             | Companion       | Skill           |
| -------------------------------- | -------------- | --------------- | --------------- | --------------- |
| No declaration                   | No declaration | Read and edit   | Read            | Read and edit   |
| 1 or 2                           | 1 or 2         | Read and edit   | Read            | Read and edit   |
| 1 or 2                           | 3 or higher    | Read only       | Read            | Inspect only    |
| 3 or higher                      | Any            | Update required | Update required | Update required |
| Invalid or duplicate declaration | —              | Reject          | Reject          | Reject          |

The file can contain one declaration directly under `gpx/metadata/extensions`.
Its prefix must be declared on the element itself with the namespace shown
above. A different prefix works. A different namespace or an element inside
another extension has no effect. Both minima are required on a declaration. Each
is a decimal integer from 1 to 999,999,999 with no sign, spaces or leading
zeros. A file that requires a higher reader level than 2 cannot be opened, and
so not edited, even if the writer level is 1.

The declaration has a stable namespace so it remains recognisable across changes
to the plan elements. Releases that predate the check can ignore the
declaration. Other programs may also discard it when saving a GPX.

## The namespace

The six plan elements are in the namespace `urn:gpeeks:gpx:1`. GPeeks writes
them with the prefix `gpeeks` and declares the namespace on each element itself,
not on `<gpx>`, so that an element can be copied or removed without touching the
rest of the file.

- `waypoint`, `settings` and `hidden` are empty: everything is in attributes,
  and the element is closed with `/>` on one line. `notes` and `title` have
  their text as their content.
- On reading and writing, an element is GPeeks' own only when its prefix is
  declared on that element with the namespace above. The prefix need not be
  `gpeeks`; an unrelated attribute merely containing the namespace does not
  count. `waypoint` must be a direct child of the waypoint's `<extensions>`;
  `settings`, `hidden`, `notes`, `title` and `surface` must be direct children
  of `<metadata><extensions>`. Lookalikes nested inside a foreign element are
  not GPeeks data.
- Direct `span` children use the prefix of `surface` and may inherit its
  namespace. Redeclaring the prefix with a different namespace invalidates the
  block.
- GPeeks rewrites its own elements on save. An unknown attribute can be lost. A
  new attribute that must survive an edit requires a higher writer level unless
  older writers already preserve it.
- There is no schema (XSD) for the namespace and no `xsi:schemaLocation` for it.
  The `1` in the name is the version; it changes if an attribute ever changes
  its meaning.

## Implementation and maintenance

How the file is read and written, step by step, is in
[Reading and writing the GPX file](reading-and-writing-gpx.md). The same format
is described for users, with the two scripts that write it, in
`Contrib/Skills/gpeeks/SKILL.md`. A change to the format is a change there too.
