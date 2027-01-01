---
name: gpeeks
description:
  Works with GPX routes for GPeeks, a macOS app for long-distance and multi-day
  adventures by bike or on foot, in the file itself, whether GPeeks is open or
  not. Adds waypoints (food, water, lodging, checkpoints) with cut-off times and
  planned stops; sets the route's settings in the file (start time, sport,
  power, weight, bike, speed on foot, breaks, fatigue), reads and writes the
  user's notes on the route, and works out the power or speed from an average
  the user expects ("about 30 km/h at 100 kg"). Use when asked to put waypoints,
  checkpoints, cut-offs, sleep or meal stops into a GPX route, to find water,
  shops, food or lodging along it, to set start time, speed, pace, power or
  weight, to plan stops around the night, a cut-off or a climb, or to explain or
  check the GPeeks file format.
---

# GPeeks waypoints in a GPX file

GPeeks keeps everything in plain GPX 1.1. A waypoint is a `<wpt>` with three
layers:

1. `<name>`: what a device shows.
2. `<sym>` and `<type>`: the device's own name for the kind of place. The
   Hammerhead Karoo imports a waypoint only if both are exactly one of its nine
   types.
3. `<extensions><gpeeks:waypoint …/></extensions>`: what the waypoint is to
   GPeeks. On opening a file this wins over the other two.

## File compatibility

Keep both scripts together with `compatibility.py` and `manifest.json`. Check
the file with `set_settings.py route.gpx` before using its plan. With no changes
requested this reads the file without saving it.

Both scripts support reader levels 1 and 2 and writer levels 1 to 3. They accept
ordinary GPX and older plans without a declaration. Each edit writes one
`gpeeks:compatibility` element in `metadata/extensions` with its own local
namespace `urn:gpeeks:compatibility:1` and the skill version in `createdWith`.
Adding a waypoint by `km` requires at least level 2 for both reading and
writing. Adding a `shelter` or `turnaround` requires writer level 3, even when
hidden. Keep the highest requirement for each level.

If the reader level is too high, stop and explain that the skill needs an
update. If only the writer level is too high, the plan can still be inspected.
Leave it unchanged, including when asked to write a copy. Report invalid or
duplicate declarations separately. Never remove the declaration, lower a
requirement or edit the XML by hand to bypass a refusal.

## Use the script

`add_waypoints.py` (next to this file) writes all of this correctly. Prefer it
to editing the XML by hand.

1. Write the waypoints as JSON, a list of objects:

   ```json
   [
     { "name": "Hotel Post", "kind": "lodging", "km": 282.0, "stop": 240 },
     {
       "name": "CP1 Innsbruck",
       "kind": "checkpoint",
       "lat": 47.2654,
       "lon": 11.3928,
       "cutoff": "2027-07-24T12:00:00+02:00",
       "note": "stamp at the bar"
     }
   ]
   ```

   **key**

   : **meaning**

   `name`

   : required; the plain name, without times

   `kind`

   : one of the kinds below; default `other`

   `km`

   : distance along the track; the waypoint is put on the track there

   `lat`, `lon`

   : instead of `km`: the place itself, kept as given

   `cutoff`

   : latest time to be through, ISO 8601 **with UTC offset**

   `stop`

   : planned stay in **minutes** (sleep, meal)

   `note`

   : the original note, stored in the `desc` attribute of `gpeeks:waypoint`

   `hidden`

   : `true`: GPeeks lists the waypoint greyed and does not draw it on the map or
   in the elevation profile, and no stage ends at it. It is not written as a
   `<wpt>`, so no device shows it (see "Hidden waypoints"); default `false`

   `stage`

   : `true` or `false`: whether a row of GPeeks' table of stages ends here.
   Leave it out to go by the kind: checkpoints, food, lodging, camping, ferries
   and transport end a stage, the others do not. A hidden waypoint ends no
   stage, whatever `stage` says

2. Run it. It writes the waypoints into the route file itself and changes
   nothing else of it: the track, the waypoints it has and GPeeks' settings stay
   as they are.

   ```bash
   python3 -I <this directory>/add_waypoints.py route.gpx waypoints.json
   # --out FILE writes a copy and leaves route.gpx alone.
   # It writes for the device the file names, for the Karoo where it names none,
   # with the times in English before the note. --profile generic omits this line.
   ```

3. Read its output: each waypoint with the kilometre it landed on. A waypoint
   more than 100 m off the track is flagged; more than 1 km off, GPeeks lists it
   as "off the track" without distance or times. (1 km is GPeeks' default; the
   user can lower the limit in its settings.) Fix the coordinates rather than
   leaving those.

4. Check the result with `xmllint --noout`, and tell the user that the waypoints
   are in their route file.

Working rules:

- "Add … to my route" means the user's own GPX file: write into it. Do not make
  a copy next to it (`--out`) unless the user asks for one; they open their
  route, do not find the waypoints, and have a second file to clear away. Do not
  ask which of the two they want.
- The route may be open in GPeeks. It notices the change within a few seconds
  and asks whether to reload the file; with its setting "Reload the file without
  asking when another program changes it" (Settings › General › Saving, off by
  default) the waypoints appear by themselves. Who answers "Don't Reload" keeps
  the window as it was, and saving from it writes over the new waypoints. So say
  once, when reporting: if the route is open in GPeeks, it asks whether to
  reload, and "Reload" shows the new waypoints.
- The script adds waypoints; it does not remove or merge. If the file already
  has some of them, say so instead of adding duplicates.
- Start and finish need no waypoint of their own: GPeeks shows both itself, the
  last stage ends at the finish, and the time the finish closes is `--cutoff` of
  `set_settings.py`. A place that lies there, such as a hotel or a station at
  the end, is a waypoint like any other.
- Take cut-off times from the source in the event's local time and write the
  offset of that place and date (for example `+02:00` for Central European
  Summer Time).
- When the source gives a place name but no kilometre or coordinates, ask or
  look the place up; do not guess coordinates.
- "km" in a road book is often measured on another version of the route. If the
  track's length differs from the road book's, say so, and prefer coordinates.
- For a stop on a particular lap or on the return journey, use `km`. The script
  saves the nearest recorded point along the route, including both its
  coordinates and its distance from the start. Gaps between segments add
  nothing. With coordinates alone, the first point wins a tie.

## Kinds

| `kind`       | meaning                          | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
| ------------ | -------------------------------- | ---------------------- | ---------------------- |
| `food`       | restaurant, café, aid station    | Food                   | Food                   |
| `water`      | tap, fountain, cemetery          | Water                  | Water                  |
| `shop`       | supermarket, shop                | Food                   | Convenience Store      |
| `toilet`     | toilet                           | Generic                | Restroom               |
| `lodging`    | hotel, hut, place to sleep       | Lodging                | Lodging                |
| `shelter`    | covered place to rest            | Generic                | Shelter                |
| `turnaround` | where the route doubles back     | Generic                | Turnaround             |
| `camping`    | campsite                         | Camping                | Campground             |
| `checkpoint` | control, checkpoint              | Generic                | Control                |
| `summit`     | pass, summit                     | Summit                 | Summit                 |
| `danger`     | hazard, bad surface, closed road | Danger                 | Danger                 |
| `parking`    | parking                          | Parking                | Parking                |
| `ferry`      | ferry                            | Generic                | Ferry                  |
| `transport`  | train, bus, cable car, shuttle   | Generic                | Ground Transportation  |
| `fuel`       | petrol station                   | Food                   | Gas Station            |
| `other`      | anything else                    | Generic                | Generic                |

The Karoo's nine types, case-sensitive: Food, Water, Parking, Camping, Lodging,
Geocache, Summit, Generic, Danger. Any other text in `<sym>` or `<type>`, or one
of the two missing, and the Karoo drops the waypoint on import (tested December
2026).

## The format, for reading or editing by hand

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

- Waypoints stand before the first `<trk>` or `<rte>`. Child order as above (GPX
  schema).
- `gpeeks:waypoint` attributes, namespace `urn:gpeeks:gpx:1` declared on the
  element itself:
  - `kind`: required, from the table.
  - `name`: the whole name, without `label`. If `<name>` is missing or only the
    beginning of it, GPeeks takes the name for cut and restores it from here.
  - `distance`: optional metres from the start, written to two decimal places.
    Both apps check the selected position against the coordinates within 0.1 m.
    An invalid or stale distance falls back to the nearest recorded point.
  - `cutoff`: ISO 8601 with offset, no fractional seconds.
  - `stop`: whole minutes.
  - `stage`: `"true"` or `"false"`: whether a stage ends at the waypoint in
    GPeeks' table of stages. Left out when the kind decides: `checkpoint`,
    `food`, `lodging`, `camping`, `ferry` and `transport` end a stage. Devices
    ignore it.
  - `desc`: always write the original note, without device-specific text. Write
    `desc=""` for an empty note. Read `<desc>` only if the attribute is absent.
    An empty attribute keeps the note empty.
  - `label`: older files store the suffix added to the name. Remove it on
    reading only if the name ends with it.
  - `sym`: the original symbol of a waypoint that came from another program.
- For the Karoo, the first line of `<desc>` gives the cut-off, the planned stop
  or both as plain text. The note starts on the next line. Without times, or for
  other profiles, the description contains only the note.
- `<cmt>` repeats cut-off and stop as text ("Cut-off <ISO>; Stop <n> min").
  GPeeks reads each of them from there only when the extension does not give it.
- GPeeks calculates arrival times and margins from the assigned distances. A
  stop shifts all later times of day.
- To rename a waypoint by hand, change `<name>` **and** the attribute `name`.
  Otherwise a new name that is the beginning of the old one is undone. The same
  goes for the [title of the route](#the-title-of-the-route).
- When editing a note, store the original in `gpeeks:waypoint` as `desc`. Build
  `<desc>` from the saved note and the times for the selected profile. Update
  `<cmt>` when the times change.
- Escape `&`, `<`, `>` in text and also `"` in attributes.

## Hidden waypoints

A waypoint hidden in GPeeks stays in its list, greyed, but is not drawn on the
map or in the elevation profile, and it ends no stage: its row goes from the
table of stages, and the stage runs on to the next waypoint that ends one.

A device shows every `<wpt>` of a file; GPX has nothing to switch one off. So a
hidden waypoint is no `<wpt>`: it stands in the `<extensions>` of `<metadata>`,
as one element of GPeeks' own with all of it in attributes. Devices and other
programs do not see it.

```xml
<metadata>
  <extensions>
    <gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" lat="47.265400" lon="11.392800" ele="574.0"
        name="Hotel Post" desc="back entrance" kind="lodging" stop="240"/>
  </extensions>
</metadata>
```

- `lat`, `lon`, `name` and `kind` are required; `ele` and `desc` stand for
  `<ele>` and `<desc>`.
- `distance`, `cutoff`, `stop`, `stage` and `sym` are as in `gpeeks:waypoint`.
  `stage` is kept and counts again once the waypoint is shown.
- The name is the plain one: no `label` or `<cmt>`.
- In an attribute, also write a line break as `&#10;`.
- One element per hidden waypoint, each on one line and closed with `/>`.
- To hide a waypoint by hand, replace its `<wpt>` by such an element; to show
  it, the other way round. GPeeks does this when the waypoint is hidden or shown
  there and the file saved. Preserve the optional `xml` attribute: it contains
  the original `<wpt>` as UTF-8 Base64, with inherited namespace declarations.
  GPeeks uses it to retain links, times and foreign extensions when showing the
  waypoint again. When manually hiding an existing waypoint, include that
  original XML rather than discarding it.
- A file can say that its hidden waypoints go to the device too:
  `includehidden="true"` in `gpeeks:settings`, set in GPeeks with "Include
  hidden waypoints". Then a hidden waypoint is a `<wpt>` like the others, and
  `gpeeks:waypoint` in its `<extensions>` has `hidden="true"`. GPX itself has no
  such attribute: devices show the waypoint, and only GPeeks and Companion hide
  it. GPeeks reads both forms and writes the one the file says on its next save.
  Do not write this form unless the user wants hidden waypoints on the device.
- With `add_waypoints.py`, `"hidden": true` writes this element.

## Notes on the route

GPeeks keeps what the user has written down about the route as a whole (what to
pack, when the ferry leaves, whom to call) in one more element in the
`<extensions>` of `<metadata>`, with the text as its content:

```xml
<metadata>
  <extensions>
    <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at Altefähr: the last one leaves at 18:30.
Tyres 40 mm &amp; mudguards, lights charged</gpeeks:notes>
  </extensions>
</metadata>
```

- Plain text with its line breaks as they are; escape `&`, `<` and `>`. GPeeks
  shows it in its side panel and puts it into the route plan, as it was typed:
  nothing in it is formatting.
- One element for each file; none when there are no notes. No device shows it.
- It is the user's own text. Read it before planning: it may say what the plan
  has to keep to. Add to it only when asked, and then keep what is there: the
  whole text is written anew, so give the old lines with the new one.
- `set_settings.py route.gpx --notes "…"` writes it, `--notes none` takes it
  out; without `--notes` the script prints the notes the file has and leaves
  them alone. With the tools of GPeeks, `get_overview` has them as `notes` and
  `set_notes` sets them.
- It is not the `<desc>` of `<metadata>`, which is the description another
  program gave the file: leave that as it is.

## The title of the route

A device or another program can cut the `<name>` of a route. GPeeks therefore
keeps the whole title in one more element in the `<extensions>` of `<metadata>`:

```xml
<gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes 2027</gpeeks:title>
```

- It is the `<name>` of the last `<trk>` or `<rte>` that has one, or else that
  of `<metadata>`. Escape `&`, `<` and `>`.
- On opening, a `<name>` that is missing or only the beginning of this title
  counts as cut, and the title is used. Any other `<name>` is a new title.
- Both scripts add the element with their next change if the file has a title
  and no such element. They leave one that is there as it is.
- A file without a `<name>` for its route gets none. GPeeks shows the name of
  the file instead: never write that here, since the file can be renamed.
- To change the title by hand, change it here **and** in each `<name>` of the
  route.

## Saved surface

Keep the optional `gpeeks:surface` in `metadata/extensions` when editing
waypoints, notes or settings. Both scripts preserve it. Only the Mac matches a
route to map data. Never invent matches from the sport or the bike type.

```xml
<gpeeks:surface xmlns:gpeeks="urn:gpeeks:gpx:1" unit="m" track="edab355d">
  <gpeeks:span from="0" to="100" kind="asphalt"/>
  <gpeeks:span from="100" to="200" kind="dirt"/>
</gpeeks:surface>
```

The parent declares its prefix locally. Its 1 to 20,000 direct `span` children
use the same prefix and namespace. They cover the track in increasing whole
metres from zero to the rounded length (at least one metre), without gaps or
overlaps. Each boundary has 1 to 15 decimal digits. The class at the midpoint of
each calculation stretch applies. The next span wins at a shared boundary. The
`track` checksum covers segment lengths in points and the ordered coordinates
rounded to millionths of a degree. See `saved_surface` in `set_settings.py`.
Changing the geometry can invalidate the block. Duplicates, invalid spans, an
unknown class name or a checksum mismatch discard all matches for the estimate.
Surface data alone requires only level 1.

## What GPeeks works out

GPeeks calculates arrivals, daylight, stages, climbs and places of supply from
the route, settings and local data. The file carries no calculated times.
`set_settings.py` estimates moving time for the whole route.

If the tools of GPeeks are among your tools (`list_routes`, `get_overview`,
`get_waypoints`, `find_supply` and the others), GPeeks is connected and the
route may be open in its window. Then use them for that route instead of the
scripts: they answer all of the above, and they add and change waypoints and
settings in the window itself, where the user sees each change at once and can
undo it. Do not write the file of a route with a script while you change the
same route with the tools.

Without them, work on the file, and do not guess what only GPeeks knows:

- The finish follows from what `set_settings.py` prints: the start, plus the
  time in motion times one plus the breaks per hour over 60, plus every planned
  stop.

  ```text
  time from start to finish = moving time · (1 + pause / 60) + every planned stop
  ```

- The arrival at a place on the way, the time in hand before a cut-off, and the
  part of the route in the night are not to be had from the file. Say so when a
  plan depends on them, and that GPeeks shows them once the route is open there.

- The script prints `using saved matches` when the GPX supplies usable surface
  data. Otherwise the Mac may know more about the ground from local maps.

### Places of supply

GPeeks finds water, shops, petrol stations, food, lodging, toilets, huts,
campsites, caravan sites and shelters along a track in OpenStreetMap. When the
user asks for places of supply along the route ("where do I get water", "a shop
about every 80 km", "what is open in the night"):

1. With the tools of GPeeks, ask `find_supply`. It has every place with its
   kilometre, its detour, the opening hours, and with a start whether it is open
   when the athlete gets there. Nothing has to be looked up.

2. Without them, look the places up on the web or a map. Say once that GPeeks
   has these places itself ("Suggest supply points" in its toolbar) and gives
   them to an assistant it is connected to, which is quicker and matches what
   the user sees on the map.

Do not mention this when the user did not ask for places found along the route,
for example when they bring their own list or a road book.

- Do not add all of them. Pick by what the user asks for: the gaps between
  places, how much there is to get (a supermarket rather than a kiosk), a small
  detour. Keep places even if OpenStreetMap says they are closed. Report
  uncertain hours for a stop the plan depends on.
- Add the picked ones as waypoints with `lat` and `lon` (not `km`), the
  `waypoint_kind` as `kind` (fall back to `kind` on older versions), the `name`
  (without one, a plain word for the kind, such as "Water"), and the opening
  hours as `note`. That is what GPeeks does when a suggestion is taken over
  there.
- OpenStreetMap can be out of date. For a stop that must not fail, tell the user
  to check it.

## The file's own settings

GPeeks also keeps a few settings in the file, so that it opens again as it was
left: one element in the `<extensions>` of `<metadata>`, in the same namespace.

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

A route on foot has `sport="hiking"` or `sport="running"` and, in place of what
is about the bike, one number:
`<gpeeks:settings … sport="hiking" flatspeed="4.5" climbrate="300" pause="10" fatigue="1"/>`.

- `start`: the planned start, ISO 8601 with offset; `daynight`: whether day and
  night are shaded in the profile (the times of day need only the start).
- `cutoff`: when the finish closes, ISO 8601 with offset, as the event gives it;
  left out when there is none. It is not a waypoint: no device sees it. Every
  time GPeeks reads needs its UTC offset: one without, or one it cannot read,
  counts as none, and GPeeks shows a warning for it. Moving the start in GPeeks
  to another day moves it by as many days.
- `sport`: `cycling`, `hiking` or `running`. It says which model the time
  estimate uses and which numbers the element has. An element without it is of a
  route for a bike.
- What the time estimate assumes for a bike: `power` (W), `mass` (kg, rider with
  bike and luggage), `bike` (`road`, `gravel`, `loaded`, `mountain`), `maxspeed`
  (km/h downhill).
- What it assumes on foot: `flatspeed` (km/h on flat, firm ground) and
  `climbrate` (the most metres of height gained in an hour). GPeeks makes the
  speed on a gradient from it, by the shape of Tobler's hiking function: fastest
  at 5 % downhill, slower the steeper it gets, up or down. Uphill no stretch is
  walked faster than `climbrate` allows.
- For every sport: `pause` (minutes stopped per hour in motion), `fatigue` (per
  cent lost per hour, of the power on a bike, of the speed on foot), `offset`
  (km/h added to the speed on every stretch, the user's own correction; may be
  negative, left out when 0).
- The element has the numbers of its sport only: no `flatspeed` or `climbrate`
  for a bike, no `power`, `mass`, `bike` or `maxspeed` on foot.
- `profile`: the device the waypoints are written for, `hammerhead_karoo`,
  `generic` or `garmin_edge_1050`, which is written as `generic`. It chooses the
  column of "Kinds" and whether the cut-off and stop precede the note.
  `add_waypoints.py` reads it; a file without it is written for the Karoo, and a
  profile the script does not know with plain names. `includehidden="true"`
  beside it: see "Hidden waypoints". Both are the user's choice in GPeeks: keep
  them as they are.
- Each file has its own; nothing of this is shared between files. A missing
  attribute of the estimate is filled with what was last used in the app;
  without `start` the file has no start.
- `add_waypoints.py` leaves this element alone. Keep it, and the
  `gpeeks:hidden`, `gpeeks:notes`, `gpeeks:title` and `gpeeks:surface` elements
  next to it, when editing a file by hand.

### Use `set_settings.py` for them

`set_settings.py` (next to this file) reads and writes this element and runs the
same time estimate as GPeeks. Prefer it to editing the XML by hand.

```bash
python3 -I <this directory>/set_settings.py route.gpx                      # only show what the file has
python3 -I <this directory>/set_settings.py route.gpx --start 2027-01-05T10:00:00+01:00
python3 -I <this directory>/set_settings.py route.gpx --speed 30 --mass 100 --bike gravel
python3 -I <this directory>/set_settings.py route.gpx --power 170 --pause 8
python3 -I <this directory>/set_settings.py trail.gpx --sport hiking --flatspeed 4.5 --pause 10
python3 -I <this directory>/set_settings.py race.gpx --sport running --pace 5:30   # 5:30 min/km on the flat
python3 -I <this directory>/set_settings.py race.gpx --sport running --speed 8     # 8 km/h on average over this route
# written into route.gpx itself;  --out FILE writes a copy instead
```

**option**

: **meaning**

`--start`

: planned start, ISO 8601 **with UTC offset** of the place and date; turns day
and night on

`--daynight on|off`

: whether day and night are shaded in the profile (needs a start)

`--cutoff`

: when the finish closes, ISO 8601 **with UTC offset**; `--cutoff none` takes it
out

`--sport`

: `cycling`, `hiking` or `running`. A change of sport takes the numbers of the
other sport out of the file, `pause`, `fatigue` and `offset` too: give them anew

`--power`

: cycling: average power while riding, in watts, at the start of the ride

`--flatspeed`

: on foot: the speed on flat, firm ground, in km/h, at the start

`--climbrate`

: on foot: the most height gained in an hour, in metres (hikers know this
figure: "I do 400 metres an hour")

`--pace`

: on foot, instead of `--flatspeed`: the same as the time a kilometre takes,
`M:SS`. GPeeks shows a runner's speed on the flat this way; the file has km/h
either way

`--speed`

: instead of `--power` or `--flatspeed`: the average **while moving**, in km/h,
that the user expects over this route; the power, or on foot the speed on the
flat, is worked out

`--mass`

: cycling: system weight in kg: rider, bike and luggage together

`--bike`

: cycling: `road`, `gravel`, `loaded` (touring bike, bikepacking), `mountain`:
sets air drag and rolling resistance

`--maxspeed`

: cycling: fastest the rider lets the bike run downhill, km/h (beyond −8 %
GPeeks takes 70 % of it)

`--pause`

: minutes stopped per hour in motion, on top of the stops planned at waypoints

`--fatigue`

: per cent of the starting power, on foot of the starting speed, lost per hour
in motion, down to 60 % at most

`--offset`

: km/h added to the speed on every stretch, e.g. `-1` when the estimate runs a
little fast; `--offset=-1` for a negative one

`--notes`

: the notes on the route as a whole, plain text, in place of those the file has;
`--notes none` takes them out. Not a setting of the estimate: see "Notes on the
route"

What it does not get stays as the file has it; as with the waypoints, the user's
own file is written, and what is said there about a route open in GPeeks holds
here too. It prints the track, the settings the estimate ran on, the time in
motion, the average and for a bike the watts per kilo. Read that back to the
user. An option of the other sport (`--power` for a hike) is refused.

The numbers of the model on foot, as in GPeeks (`Documentation/time-estimate.md`
there): speed = `flatspeed` · e^(−3.5 · |slope + 0.05|) / e^(−0.175), slope as
rise over run, so fastest at 5 % downhill; uphill at most `climbrate` metres of
height an hour; fatigue takes its per cent of the speed and of that limit per
hour, down to 60 %; nobody is slower than 0.9 km/h. Without settings GPeeks
starts from 4.5 km/h and 300 m an hour for hiking, 10 km/h and 600 m an hour for
running, no breaks and 1 % fatigue. `--speed` looks for a `flatspeed` between
0.5 and 40 km/h and writes it rounded up to a hundredth; `--pace` writes km/h to
a thousandth.

The estimate and `--speed` both use the saved surface. Cycling multiplies
rolling resistance by 1.3 for `compacted`, 1.7 for `gravel`, 1.8 for `cobbles`
and 2.5 for `dirt`. On foot, multiply speed by 0.95 for `gravel` or 0.90 for
`dirt` before applying the climb limit. All other supported classes, including
`asphalt` and `unknown`, have factor 1. Without matches, assume asphalt on a
bike and firm ground on foot.

### From what the user says to the options

The user rarely knows their power; they know a speed and a weight. Work
backwards:

- "About a 30 average at 100 kg system weight" → `--speed 30 --mass 100`. The
  script finds the power that gives exactly this average **on this route**,
  hills included, and writes it.
- A weight without "system" is usually the rider alone: add the bike and luggage
  (road bike about 8–9 kg, gravel 10–11 kg, loaded for bikepacking 15–25 kg), or
  ask.
- Take the bike from the route and the event (road race → `road`, gravel event →
  `gravel`, self-supported multi-day with bags → `loaded`). It changes the
  result a lot; say which one you took.
- "Average" normally means the moving average, which is what `--speed` wants. If
  the user means the overall average including breaks, either set `--pause` to
  their breaks and give the moving speed, or work it out: moving = overall × (1
  \+ pause / 60).
- `--speed` writes all six numbers of the estimate, because a worked-out power
  only holds for the numbers it was worked out with. With fatigue above 0 the
  power written is the one at the **start**; it fades from there, so it is
  higher than the average power of the route. If the user gave a speed for the
  whole route and nothing about fading, keep the file's fatigue and say what it
  is; `--fatigue 0` makes the written power the average power.
- Check the result for sense before reporting it, by the watts per kilo of
  system weight the script prints: below about 1.5 W/kg is an easy touring pace,
  1.5–2.5 W/kg a trained amateur over many hours, above 3 W/kg for hours is
  racing level. If the speed asks for more than the user can plausibly hold for
  the length of this route, say so and name the likely cause (wrong bike kind,
  an average meant for a flat route, fatigue set high) instead of silently
  writing it.
- If the script says the speed is out of reach, the downhill limit
  (`--maxspeed`) or the fading power is in the way; tell the user rather than
  raising them on your own.
- On foot the user knows a speed or a pace. "I walk about 4.5 km/h" or "5 km/h
  on the flat" is `--flatspeed`; a pace on the flat ("I run 5:30 on the road")
  is `--pace 5:30`, a pace per mile is to be made one per kilometre first
  (divide by 1.609). "I do about 3.5 km/h in the mountains" or a finishing time
  for this route ("the 100 km in 14 h" = 7.1 km/h, breaks taken off first) is an
  average: `--speed`, and the script finds the speed on the flat that gives it
  on this route.
- Take the sport from the route and the event (a trail, a trek, a pilgrim's way
  → `hiking`; a trail race, an ultramarathon → `running`), and ask when it is
  not plain. A file that names no sport is read as a route for a bike.
- On foot, check the speed on the flat the script prints for sense: 4–5.5 km/h
  is a hiker, with a heavy pack rather 3.5–4.5; 7–9 km/h an ultra runner over
  many hours, 10–13 km/h a trained runner over a few. The model knows the
  gradient but not the path: on rough alpine ground GPeeks is too fast, and a
  lower `--climbrate` (250 for scree and secured passages) or a negative
  `--offset` has to say so. On a route with much climbing the maximum ascent per
  hour decides the time more than the speed on the flat: ask for it, or keep the
  300 of the signposts and say so.
- A start time is given in the local time of the start; write the offset of that
  place and date. Setting the start does not move cut-offs; those are absolute
  times of their own.
