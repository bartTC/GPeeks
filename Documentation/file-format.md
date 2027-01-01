---
summary: >-
  How a plan is stored in a GPX 1.1 file: the GPeeks elements for waypoints,
  settings, notes and surface, what a reader and a writer do with them, and the
  compatibility levels a file declares.
---

# The GPeeks file format

GPeeks stores a plan in a GPX 1.1 file. The track, the waypoints and their names
are ordinary GPX. Six elements of GPeeks' own describe the plan, and a seventh
declares the minimum support needed to read or change that plan. Other GPX
readers can ignore all seven.

This article is the reference for the file itself: what stands in it, what each
value means, and what a program that reads or changes it has to do. It holds for
GPeeks for Mac, Companion and the GPeeks skill alike. What each app does beyond
these rules is in
[Opening and saving a GPX file on the Mac](reading-and-writing-gpx.md) and
[How Companion handles GPX files](companion.md).

For ordinary use, the GPX file itself is what to save and share: it carries the
waypoints, route settings, notes and any known surface matches. Hidden waypoints
are stored in GPeeks extensions that other programs may discard. A program that
discards them also discards the original waypoint data GPeeks keeps for them:
links, time stamps and other programs’ extensions.
[Known issues](known-issues.md) lists what matters before a plan is moved
between tools.

## Terms

**Term**

: **Meaning**

plan

: What GPeeks adds to a route: the kinds, cut-offs and planned stops of its
waypoints, the hidden waypoints, the settings of the route, its notes and its
saved surface.

reader

: A program that takes a plan from the file. GPeeks for Mac, Companion and the
GPeeks skill are readers.

writer

: A program that changes a file with a plan. GPeeks for Mac is one, and so is
the GPeeks skill in `Contrib/Skills/gpeeks/`, which edits a file for an
assistant without the app. Companion is none: it keeps the original bytes of the
file and stores its own edits apart from them.

own element

: One of the seven elements of GPeeks, recognised as
[Namespaces and ownership](#namespaces-and-ownership) says.

foreign

: Whatever else a file holds beyond GPX 1.1 and GPeeks' own elements, such as
the extensions of other programs.

## A complete file

A route of three track points with every part of a plan: one waypoint, one
hidden waypoint, the settings, the notes, the title, a saved surface and the
declaration.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="Route planner" xmlns="http://www.topografix.com/GPX/1/1">
  <metadata>
    <name>Round the lakes 2027</name>
    <extensions>
      <gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" lat="47.268000" lon="11.397000" ele="580.0"
          name="Hotel Post" desc="back entrance" kind="lodging" stop="240"/>
      <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
          daynight="true" cutoff="2027-07-24T18:00:00+02:00" sport="cycling" power="150" mass="90"
          bike="gravel" maxspeed="45" pause="5" fatigue="1" profile="hammerhead_karoo"/>
      <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Tyres 40 mm &amp; mudguards, lights charged</gpeeks:notes>
      <gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes 2027</gpeeks:title>
      <gpeeks:surface xmlns:gpeeks="urn:gpeeks:gpx:1" unit="m" track="be10bb22">
        <gpeeks:span from="0" to="433" kind="asphalt"/>
        <gpeeks:span from="433" to="862" kind="gravel"/>
      </gpeeks:surface>
      <gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1"
          createdWith="1.3" minReader="1" minWriter="1"/>
    </extensions>
  </metadata>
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
          desc="stamp at the bar" cutoff="2027-07-24T12:00:00+02:00" stop="30"/>
    </extensions>
  </wpt>
  <trk>
    <name>Round the lakes 2027</name>
    <trkseg>
      <trkpt lat="47.262000" lon="11.390000"><ele>572.0</ele></trkpt>
      <trkpt lat="47.265400" lon="11.392800"><ele>574.0</ele></trkpt>
      <trkpt lat="47.268000" lon="11.397000"><ele>580.0</ele></trkpt>
    </trkseg>
  </trk>
</gpx>
```

| Element                | Direct parent                  | In a file                    | Content                | Described under                                         |
| ---------------------- | ------------------------------ | ---------------------------- | ---------------------- | ------------------------------------------------------- |
| `gpeeks:compatibility` | `<extensions>` of `<metadata>` | none or one                  | attributes             | [File compatibility](#file-compatibility)               |
| `gpeeks:settings`      | `<extensions>` of `<metadata>` | none or one                  | attributes             | [The settings of the route](#the-settings-of-the-route) |
| `gpeeks:title`         | `<extensions>` of `<metadata>` | none or one                  | text                   | [The title of the route](#the-title-of-the-route)       |
| `gpeeks:notes`         | `<extensions>` of `<metadata>` | none or one                  | text                   | [The notes on the route](#the-notes-on-the-route)       |
| `gpeeks:surface`       | `<extensions>` of `<metadata>` | none or one                  | `gpeeks:span` children | [Saved surface](#saved-surface)                         |
| `gpeeks:hidden`        | `<extensions>` of `<metadata>` | one for each hidden waypoint | attributes             | [A hidden waypoint](#a-hidden-waypoint)                 |
| `gpeeks:waypoint`      | `<extensions>` of a `<wpt>`    | none or one in each `<wpt>`  | attributes             | [`gpeeks:waypoint`](#gpeekswaypoint)                    |

The rest of a plan is in standard GPX elements:

- **The track** is the `<trkpt>` of the file, or its `<rtept>` where it has no
  track points ([The track and its name](#the-track-and-its-name)).
- **The name of the route** is the `<name>` of the track or route and of
  `<metadata>`, and stands whole in `gpeeks:title`.
- **A waypoint** is a `<wpt>`. Its `<name>`, `<cmt>`, `<desc>`, `<sym>` and
  `<type>` carry the plan in a form that devices show
  ([The standard elements](#the-standard-elements)).

## What is not in the file

- **Calculated times and distances.** On opening, a reader recalculates the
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
- **The source of the heights.** Heights that GPeeks fetched are ordinary
  `<ele>` values. Nothing in the file says where they came from.

## Namespaces and ownership

The six plan elements are in the namespace `urn:gpeeks:gpx:1`, and
`gpeeks:compatibility` is in `urn:gpeeks:compatibility:1`. A writer uses the
prefix `gpeeks` and declares the namespace on each element itself, not on
`<gpx>`, so that an element can be copied or removed without touching the rest
of the file.

On reading and on writing, an element is GPeeks' own only when all of this
holds:

- Its prefix is declared on that element with one of the two namespaces. The
  prefix need not be `gpeeks`. A prefix declared on an enclosing element does
  not count, and neither does an unrelated attribute that merely contains the
  namespace.
- `waypoint` is a direct child of the `<extensions>` of a `<wpt>`, which is
  itself a direct child of `<gpx>`. The other six are direct children of
  `<metadata><extensions>`. Lookalikes nested inside a foreign element are not
  GPeeks data.

Further rules:

- Direct `span` children use the prefix of `surface` and may inherit its
  namespace. Redeclaring the prefix with a different namespace invalidates the
  block.
- `waypoint`, `settings`, `hidden` and `compatibility` are empty: everything is
  in attributes, and the element is closed with `/>` on one line. `notes` and
  `title` have their text as their content.
- There is no schema (XSD) for the namespaces and no `xsi:schemaLocation` for
  them. The `1` in `urn:gpeeks:gpx:1` is the version; it changes if an attribute
  ever changes its meaning. The namespace of the declaration is stable, so the
  declaration remains recognisable across changes to the plan elements.

## Value types

The tables of attributes below name these types.

**Type**

: **Form**

time

: A date and a time to the second with its UTC offset, as ISO 8601 writes them:
`2027-07-24T12:00:00+02:00`, or with `Z` for UTC. It has no fractions of a
second. A writer uses the offset of the route's time zone, the one at the first
point of the track (see [The time zone](times-and-daylight.md#the-time-zone)). A
time in any other form, one without its offset among them, cannot be read and
counts as not given.

number

: A decimal number with a point. Each attribute names its unit and the least
value it takes. A value that is no number, or lies below that, counts as not
given.

text

: Any characters, with `&`, `<` and `>` escaped. In an attribute, `"` is written
as `&quot;`, a line break as `&#10;`, a tab as `&#9;` and a carriage return as
`&#13;`. An XML parser reads a line break, a tab or a carriage return that
stands in an attribute as it is back as a space. In the content of
`gpeeks:notes` and `gpeeks:title` a line break stays as it is, and only a
carriage return is written as `&#13;`.

place

: `lat` and `lon` in decimal degrees: a latitude from −90 to 90 and a longitude
from −180 to 180. A writer gives six decimals. A track point, a waypoint or a
hidden waypoint without such a place is left out on reading.

height

: Metres, written with one decimal. A height below −500 m or above 9000 m is no
height: the point is kept without one.

## The track and its name

GPeeks' own elements hang on an ordinary GPX file. These rules say which of its
points and names count.

### Points and segments

- Track points are the `<trkpt>` directly in `<gpx><trk><trkseg>`, route points
  the `<rtept>` directly in `<gpx><rte>`, and waypoints the `<wpt>` directly in
  `<gpx>`. Their fields (`<ele>`, `<name>`, `<cmt>`, `<desc>`, `<sym>`,
  `<type>`) must be direct children too. Points, and fields of these names,
  nested in foreign extensions change neither the route nor its waypoints.
- Each `<trkseg>` is a segment, and so is each `<rte>`. A segment without a
  point at a valid place is none. The segments are one route, one after the
  other, and the gap between two adds no distance
  ([Distance](distance-and-climbs.md#distance)).
- A `<rte>` in a file that also has track points is left out: it is the plan the
  track was made from, the points a device is to route through, and the track is
  the way it found (TomTom MyDrive writes both). A file of routes alone is its
  routes.
- Everything else in the file is skipped: time stamps, links, other programs'
  extensions.

### The name of the track

The name of the route is the `<name>` of a `<trk>` or `<rte>`, the last one if
there are several, else the `<name>` of `<metadata>`, else the name of the file
without its extension.

- A `<name>` counts only as a direct child of `<trk>`, `<rte>` or `<metadata>`.
  The `<name>` of the `<author>` in `<metadata>`, the names of waypoints and of
  points, and names inside foreign extensions are not the name of the route.
- Where the file has a `gpeeks:title`, the name is compared with it as
  [Original names](#original-names) says.

## File compatibility

The Mac app and the skill record two minimum levels each time they save a GPX.
The reader level covers understanding the plan. The writer level covers
preserving it through an edit. All three readers support levels 1 and 2. The Mac
app and the skill support writer levels 1 to 3. Companion reads a file at any
writer level because it never rewrites the GPX.

A selected waypoint distance requires reader and writer level 2. A reader that
ignores the distance could assign a stop to the wrong visit. A writer that
discards it could change the plan on the next save.

A `shelter` or `turnaround` waypoint requires writer level 3, even when hidden.
Older readers can show a fallback symbol, but saving with an older writer could
replace the original kind. A plan with both a selected distance and one of these
kinds requires reader level 2 and writer level 3. A plan with neither feature
needs only level 1 for both.

```xml
<gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1"
  createdWith="1.3" minReader="1" minWriter="1"/>
```

In this example, a reader at level 1 can open a plan saved by GPeeks 1.3.

| Attribute     | Value                              | Written | Meaning                                                                                                              |
| ------------- | ---------------------------------- | ------- | -------------------------------------------------------------------------------------------------------------------- |
| `createdWith` | text                               | always  | the last GPeeks release or skill that wrote the file, for example `GPeeks skill 6`; informational, and can be absent |
| `minReader`   | whole number from 1 to 999,999,999 | always  | the least reader level that understands the plan                                                                     |
| `minWriter`   | whole number from 1 to 999,999,999 | always  | the least writer level that preserves the plan through an edit                                                       |

The GPX version and the original `creator` stay unchanged.

| minReader                        | minWriter      | Mac             | Companion       | Skill           |
| -------------------------------- | -------------- | --------------- | --------------- | --------------- |
| No declaration                   | No declaration | Read and edit   | Read            | Read and edit   |
| 1 or 2                           | 1 to 3         | Read and edit   | Read            | Read and edit   |
| 1 or 2                           | 4 or higher    | Read only       | Read            | Inspect only    |
| 3 or higher                      | Any            | Update required | Update required | Update required |
| Invalid or duplicate declaration | —              | Reject          | Reject          | Reject          |

The file can contain one declaration directly under `gpx/metadata/extensions`.
Its prefix must be declared on the element itself with the namespace shown
above. A different prefix works. A different namespace or an element inside
another extension has no effect. Both minima are required on a declaration. Each
is a decimal integer from 1 to 999,999,999 with no sign, spaces or leading
zeros. A file that requires a higher reader level than 2 cannot be opened, and
so not edited, even if the writer level is 1.

Other programs may discard the declaration when saving a GPX.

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

| Attribute       | Value                                             | Written                                      | Meaning                                                                                                                                                                                  |
| --------------- | ------------------------------------------------- | -------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `start`         | time                                              | when the route has a planned start           | the planned start                                                                                                                                                                        |
| `daynight`      | `true` or `false`                                 | always                                       | whether day and night are shaded in the profile; `true` only with a start                                                                                                                |
| `cutoff`        | time                                              | when the finish has a cut-off                | when the finish closes. It needs no start. No device sees it: it is not a waypoint. [Cut-offs and the start](times-and-daylight.md#cut-offs-and-the-start) says how it follows the start |
| `sport`         | `cycling`, `hiking`, `running`                    | always                                       | what the route is for: it says which model the time estimate uses and which of the attributes below the element has                                                                      |
| `power`         | number: watts, at least 1                         | cycling                                      | average power while riding at the start; fatigue lowers it over the ride, to 60 % of it at the lowest                                                                                    |
| `mass`          | number: kg, at least 1                            | cycling                                      | rider, bike and luggage together                                                                                                                                                         |
| `bike`          | `road`, `gravel`, `loaded`, `mountain`            | cycling                                      | sets air drag and rolling resistance                                                                                                                                                     |
| `maxspeed`      | number: km/h, at least 1                          | cycling                                      | the fastest the rider lets the bike run downhill                                                                                                                                         |
| `flatspeed`     | number: km/h, at least 0.1                        | hiking and running                           | the speed on flat, firm ground at the start, lowered by fatigue. In km/h for running too, where GPeeks shows and takes it as a pace: 5:30 min/km is `10.909`                             |
| `climbrate`     | number: metres, at least 1                        | hiking and running                           | the most height gained in an hour at the start, lowered by fatigue with the speed; a limit for steep stretches, not an average                                                           |
| `pause`         | number: minutes, 0 or more                        | always                                       | stopped per hour in motion                                                                                                                                                               |
| `fatigue`       | number: per cent, 0 or more                       | always                                       | lost per hour in motion: of the starting power on a bike, of the starting speed and height limit on foot. Never more than 40 % of the start is lost                                      |
| `offset`        | number: km/h, may be negative                     | when it is not 0                             | added to the speed on every stretch                                                                                                                                                      |
| `profile`       | `generic`, `hammerhead_karoo`, `garmin_edge_1050` | always                                       | the device the waypoints are written for: it chooses their `<sym>` and `<type>` in [The kinds](#the-kinds) and whether the cut-off and stop precede the note                             |
| `includehidden` | `true`                                            | when hidden waypoints are written as `<wpt>` | hidden waypoints are written as `<wpt>` too, so that the device shows them; see [A hidden waypoint](#a-hidden-waypoint)                                                                  |

- One element for each file. A number without a fraction is written without one.
- The element has the numbers of its sport only. A route for a bike has no
  `flatspeed` and no `climbrate`, one on foot has no `power`, `mass`, `bike` or
  `maxspeed`; where one is there all the same, it is not read.
- An element without `sport`, or with one a reader does not know, is of a route
  for a bike.
- An attribute of the estimate that is missing, or whose value is out of its
  range, counts as not given. What stands in for it is the reader's own rule: on
  the Mac
  [Values the file does not give](reading-and-writing-gpx.md#values-the-file-does-not-give),
  in Companion
  [Ride settings and missing data](companion.md#ride-settings-and-missing-data).
  Without `start` the file has no start.
- A `start` or `cutoff` that cannot be read counts as none. The Mac reports the
  value it could not read, and a save leaves it out; the same for the `cutoff`
  of a waypoint.
- `includehidden` is read only beside a `profile`. A file without `profile`
  names no device and says nothing about its hidden waypoints
  ([Files from earlier releases](#files-from-earlier-releases)).
- A `profile` that a reader does not know is read as `generic`.
- What the numbers do is in [Time estimate](time-estimate.md).

## The title of the route

```xml
<gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes 2027</gpeeks:title>
```

The whole title of the route, kept beside the `<name>` elements that a device, a
service or another program can cut or drop.

- The title is the content of the element. The element has no attribute but its
  namespace.
- One element for each file. Of several the first is read.
- A file that [names its track](#the-name-of-the-track) nowhere has no
  `gpeeks:title` either: a reader then shows the name of the file, which can
  change.
- [Original names](#original-names) says how a reader chooses between the title
  and `<name>`.

## The notes on the route

```xml
<metadata>
  <extensions>
    <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at Altefähr: the last one leaves at 18:30.
Tyres 40 mm &amp; mudguards, lights charged</gpeeks:notes>
  </extensions>
</metadata>
```

What the athlete has written down about the route as a whole.

- The text is the content of the element, with its line breaks as they are and
  `&`, `<` and `>` escaped; a carriage return is written as `&#13;`. The element
  has no attribute but its namespace.
- The file holds the text as it was typed. The Mac shows it so and puts it into
  the route plan; Companion formats Markdown in it
  ([Ride and waypoint notes](companion.md#ride-and-waypoint-notes)).
- One element for each file, left out when there are no notes: a text of nothing
  but spaces and line breaks is none. Of several in a file the first is read.
- No device shows the notes: a device does not read the element.
- It is not the `<desc>` of `<metadata>`. That is the description another
  program gave the file, and it stays as it is; why the notes are kept apart
  from it is in
  [Decisions](decisions.md#route-notes-preserve-the-original-description).

## Saved surface

A single optional `gpeeks:surface` records the [matched ground](surface.md) in
metres along the track. A writer joins adjacent stretches of the same class and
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

`gpeeks:surface` has these attributes:

| Attribute | Value                              | Written | Meaning                                         |
| --------- | ---------------------------------- | ------- | ----------------------------------------------- |
| `unit`    | `m`                                | always  | the unit of every boundary: metres              |
| `track`   | eight lowercase hexadecimal digits | always  | the checksum of the track the matches belong to |

Each `gpeeks:span` has these:

| Attribute | Value                                                          | Written | Meaning                         |
| --------- | -------------------------------------------------------------- | ------- | ------------------------------- |
| `from`    | whole metres: 1 to 15 ASCII decimal digits                     | always  | where the span starts, included |
| `to`      | whole metres: 1 to 15 ASCII decimal digits                     | always  | where the span ends, excluded   |
| `kind`    | `asphalt`, `compacted`, `gravel`, `cobbles`, `dirt`, `unknown` | always  | the class of ground on the span |

- There must be 1 to 20,000 direct `span` children with no child elements. The
  first span starts at zero. Each span has positive length and starts at the
  previous end. The final end must equal the rounded track length, at least 1 m.
- Each calculation stretch takes the class at its midpoint. The number of
  stretches is the distance in metres divided by 100, rounded down and limited
  to 1 through 20,000.
- The checksum in `track` is worked out like this. Starting at 2166136261,
  process each nonempty segment in route order. Take its point count, then the
  latitude and longitude of each point in order, leaving out one without a valid
  latitude and longitude. Convert each coordinate to
  `floor(degrees × 1,000,000 + 0.5)`. For each count or coordinate, XOR the
  current value with the low 32 bits of that integer (two’s complement for a
  negative one), multiply by 16777619 and keep the low 32 bits. Heights do not
  enter the checksum. Small coordinate changes or a checksum collision can go
  undetected.

Duplicate blocks, invalid spans, a different checksum, zero distance or only
unknown matches leave the track without a saved surface. The rest of a
well-formed GPX remains usable. Surface data alone requires only level 1.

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
        desc="stamp at the bar" cutoff="2027-07-24T12:00:00+02:00" stop="30"/>
  </extensions>
</wpt>
```

A waypoint has three layers. The first two are for devices, the third is for
GPeeks, and on reading the third wins.

### The standard elements

| Element           | What a writer writes                                                          | What a reader takes                                                  |
| ----------------- | ----------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| `lat`, `lon`      | the place, six decimals                                                       | the place; a waypoint at no place on Earth is left out               |
| `<ele>`           | the height of the track there, one decimal; none for a waypoint off the track | the height, if between −500 and 9000 m                               |
| `<name>`          | the full name                                                                 | the name, as in [Original names](#original-names)                    |
| `<cmt>`           | `Cut-off <time>; Stop <n> min`, the parts that the waypoint has               | cut-off and stop, each only where `gpeeks:waypoint` does not give it |
| `<desc>`          | the note with any Karoo times first                                           | the note when the extension has no `desc` attribute                  |
| `<sym>`, `<type>` | both the same text: the device's name for the kind                            | the kind, where there is no `gpeeks:waypoint`                        |

- For the Karoo, the first line of `<desc>` gives the cut-off, the planned stop
  or both as plain text. The note starts on the next line. Without times, or for
  other profiles, the description contains only the note.
- A `<cmt>` is GPeeks' own text when every part of it between semicolons starts
  with "Cut-off" or "Stop". Any other is somebody else's comment and stays as it
  is.
- Waypoints stand before the first `<trk>` or `<rte>`, with their children in
  the order of the GPX schema.

### `gpeeks:waypoint`

| Attribute  | Value                                       | Written                                     | Meaning                                                                                                                                  |
| ---------- | ------------------------------------------- | ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `kind`     | one of [the kinds](#the-kinds)              | always                                      | what the waypoint is                                                                                                                     |
| `name`     | text                                        | when the waypoint has a name                | the whole name, without `label`; see [Original names](#original-names)                                                                   |
| `desc`     | text                                        | always, empty for a waypoint without a note | the original waypoint note, including line breaks, without device-specific text                                                          |
| `cutoff`   | time                                        | when the waypoint has a cut-off             | the latest time to be through                                                                                                            |
| `stop`     | whole minutes, above 0                      | when the waypoint has a planned stop        | the planned stay                                                                                                                         |
| `hidden`   | `true`                                      | for a hidden waypoint written as `<wpt>`    | the waypoint is hidden; only with `includehidden`, see [A hidden waypoint](#a-hidden-waypoint)                                           |
| `distance` | number: metres from the start, two decimals | for a selected position                     | the [selected position](#a-selected-position-along-the-track) on the route, including the intended pass on a repeated road               |
| `stage`    | `true` or `false`                           | where the kind does not decide              | whether a stage ends here; without it, `checkpoint`, `food`, `lodging`, `camping`, `ferry` and `transport` end one and the others do not |
| `sym`      | text                                        | when the waypoint came with one             | the symbol the waypoint came with from another program                                                                                   |
| `label`    | text                                        | never; only read                            | the suffix added to `<name>` in older files, including its leading " · "                                                                 |

Reading is forgiving: a `kind` a reader does not know, or a `<wpt>` without the
element, gets its kind from `<sym>`, `<type>` and the name (`WaypointMapping` on
the Mac). A `cutoff` that is no time and a `stop` that is no number above 0
count as not there. A `stage` that is neither `true` nor `false` leaves the
decision to the kind. A `label` the name does not end with is ignored.

### Waypoint notes

A reader takes the original note from the `desc` attribute of `gpeeks:waypoint`.
An explicit `desc=""` keeps the note empty, even when `<desc>` contains times or
text added by another program. This prevents a planned stop from appearing twice
on the next export.

Only a missing attribute makes the GPX description the note. This covers files
from other programs and from [earlier releases](#files-from-earlier-releases).
The next save stores that note in the extension.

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

| Attribute  | Value                                       | Written                                | Meaning                                                                         |
| ---------- | ------------------------------------------- | -------------------------------------- | ------------------------------------------------------------------------------- |
| `lat`      | place                                       | always                                 | the latitude                                                                    |
| `lon`      | place                                       | always                                 | the longitude                                                                   |
| `ele`      | height                                      | when the waypoint has a height         | stands for `<ele>`                                                              |
| `name`     | text                                        | always                                 | the plain name: there is no `label` and no `<cmt>`                              |
| `desc`     | text                                        | when the waypoint has a note           | stands for `<desc>`                                                             |
| `kind`     | one of [the kinds](#the-kinds)              | always                                 | what the waypoint is                                                            |
| `cutoff`   | time                                        | when the waypoint has a cut-off        | as in `gpeeks:waypoint`                                                         |
| `stop`     | whole minutes, above 0                      | when the waypoint has a planned stop   | as in `gpeeks:waypoint`                                                         |
| `distance` | number: metres from the start, two decimals | for a selected position                | as in `gpeeks:waypoint`                                                         |
| `stage`    | `true` or `false`                           | where the kind does not decide         | as in `gpeeks:waypoint`; it is kept and counts again once the waypoint is shown |
| `sym`      | text                                        | when the waypoint came with one        | as in `gpeeks:waypoint`                                                         |
| `xml`      | Base64                                      | when the waypoint was a `<wpt>` before | the original `<wpt>`, kept while the waypoint is hidden                         |

- One element for each hidden waypoint. Without a place on Earth in `lat` and
  `lon` the element is skipped on reading.
- `xml` is the original `<wpt>` text encoded as UTF-8 Base64, including
  inherited namespace declarations. It preserves links, time stamps and foreign
  extensions while hidden. When shown again, this original is patched with the
  current GPeeks fields. Treat it as opaque data; it is not shown on a device.

With `includehidden="true"` in
[the settings of the route](#the-settings-of-the-route) a hidden waypoint is a
`<wpt>` like the others, and `gpeeks:waypoint` in its `<extensions>` has
`hidden="true"`. GPX itself has no such attribute: devices show the waypoint,
and only GPeeks and Companion hide it. A reader takes both forms, and a writer
writes the one the settings say.

## Original names

A device, a service or another program can cut a name or drop it. The file
therefore keeps each waypoint name in `name` of `gpeeks:waypoint`, and the title
of the route in [`gpeeks:title`](#the-title-of-the-route).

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
  [names the track](#the-name-of-the-track).
- Without `name` or `gpeeks:title`, `<name>` counts as it stands, without
  `label`.
- The originals are only there while the extensions are. A service that writes a
  new GPX without them has discarded the whole names too.
- They need no higher level of [compatibility](#file-compatibility): `<name>`
  has the whole name as well when a writer saves.

## A selected position along the track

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

A writer gives `distance` only to a position that was selected, hidden waypoints
included. A position inferred from coordinates alone is not written with a
`distance`. A different route that visits the same coordinates at the same
distance can still pass the check.

## The kinds

| `kind`       | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
| ------------ | ---------------------- | ---------------------- |
| `food`       | Food                   | Food                   |
| `water`      | Water                  | Water                  |
| `shop`       | Food                   | Convenience Store      |
| `toilet`     | Generic                | Restroom               |
| `lodging`    | Lodging                | Lodging                |
| `shelter`    | Generic                | Shelter                |
| `turnaround` | Generic                | Turnaround             |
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
[The FIT course for a Garmin Edge](fit-course.md).
[Hammerhead Karoo](hammerhead-karoo.md#types-and-symbols) shows which GPX types
appear on the Dashboard map. [Garmin Edge](garmin-edge.md#types-and-symbols)
shows which plain names Garmin Connect recognises on import.

## What a writer keeps and changes

Both writers patch the text of the file they were given, and neither builds a
new XML document. These rules keep a plan, and everything else in the file,
intact through an edit.

- **The declaration is checked at the moment of writing**, in the file that is
  changed and in an existing file that is about to be replaced. Where
  `minWriter` is above the writer's own level, nothing is written
  ([File compatibility](#file-compatibility)).
- **What is not GPeeks' own stays as it was:**
  - the original `creator` and the time in `<metadata>`
  - the track: points, segments, time stamps, and the extensions of other
    programs (heart rate, power, colours of the line)
  - in a `<wpt>` that was in the file: `<link>`, `<time>`, other programs'
    extensions, and a `<cmt>` that is not GPeeks' own
  - the layout of the file: indentation, line ends, the digits of numbers that
    were not changed
- **Own elements are written whole.** A writer replaces an element of GPeeks'
  own instead of editing it. An attribute it does not know can be lost. A new
  attribute that must survive an edit requires a higher writer level unless
  older writers already preserve it.
- **Each save declares what the plan needs**: the release or skill that wrote
  the file and the two minimum levels, in a single
  [declaration](#file-compatibility).

The Mac changes more than waypoints and settings when asked to: the direction of
the track, its heights and its name.
[Opening and saving a GPX file on the Mac](reading-and-writing-gpx.md) has the
steps of a save.

## Files from earlier releases

A file keeps the form of the release that last saved it until a newer one saves
it again.

**In the file**

: **How it is read**

No `gpeeks:compatibility`

: The file is from GPeeks 1.0 or from another program, and counts as reader and
writer level 1. GPeeks 1.0 predates the compatibility check: it ignores a
declaration and can lose a selected `distance` on save.

`gpeeks:waypoint` without `desc`

: The file is from GPeeks 1.0 to 1.2 or from another program. The GPX `<desc>`
is the note ([Waypoint notes](#waypoint-notes)).

No `name` and no `gpeeks:title`

: The file is from GPeeks 1.1 or older. `<name>` counts as it stands, without
`label` ([Original names](#original-names)). GPeeks 1.1 discards `name` on
saving and preserves `gpeeks:title`.

`label` in `gpeeks:waypoint`

: An older file has a suffix behind the name in `<name>` and repeats it in
`label`. A reader takes it off the name. A writer puts the full name alone into
`<name>` and writes no `label`.

`gpeeks:settings` without `profile`

: The file is from GPeeks 1.1 or earlier and names no device. What the Mac
assumes is in
[Values the file does not give](reading-and-writing-gpx.md#values-the-file-does-not-give).

`gpeeks:surface` in GPeeks 1.0

: GPeeks 1.0 ignores the matches and can produce a different estimate. It
preserves the block when editing settings or waypoints.

## The schemas

`Documentation/schemas/` has an XML Schema (XSD 1.0) for each of the two
namespaces. They declare the elements, attributes and values of this article in
a form a program can check.

**File**

: **Declares**

`gpeeks-gpx-1.xsd`

: The six elements of `urn:gpeeks:gpx:1`.

`gpeeks-compatibility-1.xsd`

: `gpeeks:compatibility` in `urn:gpeeks:compatibility:1`.

`gpx-file.xsd`

: Nothing of its own. It takes any GPX 1.1 file and has a validator check each
GPeeks element in it against the other two.

`just gpx validate route.gpx` checks a file and names each element that does not
fit. Any validator for XSD 1.0 can use `gpx-file.xsd` as well. It lets an
element pass that has a GPeeks namespace and a name neither schema declares; the
command reports that too.

- **The schemas describe what a writer writes.** A reader takes more: a value a
  schema rejects, such as a `kind` no reader knows or a `cutoff` without an
  offset, is read as not given.
- **A file that passes need not be a correct plan.** A schema of this kind
  cannot say where an element stands or how often, that its namespace is
  declared on the element itself, that the spans follow each other without a
  gap, that the checksum fits the track, which settings go with which sport, or
  which level a plan needs. Those rules are in this article alone.
- **Nothing of GPX itself is checked**, and nothing another program added.
- **No file names a schema.** A writer writes no `xsi:schemaLocation`, and the
  two namespaces are names, not addresses.

## Code reference

On the Mac, `GPXLoader` in `GPX.swift` reads the format and `GPXWriter.swift`
writes it; `GPXCompatibility.swift` holds the declaration and `GPXSurface.swift`
the saved surface. Companion reads the format in `Companion/src/lib/gpx.ts` and
`surface.ts`. The skill writes it with the scripts in `Contrib/Skills/gpeeks/`,
and `SKILL.md` there describes it for users. A change to the format is a change
in all three.

The shared samples are in `Fixtures/` (`Fixtures/README.md`). `just gpx parity`
compares what the Mac and Companion read from them.
