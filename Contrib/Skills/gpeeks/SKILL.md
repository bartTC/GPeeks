---
name: gpeeks
description: Works with GPX routes for GPeeks, a macOS app for long-distance and multi-day adventures by bike or on foot. Adds waypoints (food, water, lodging, checkpoints) with cut-off times and planned stops; sets the route's settings in the file (start time, sport, power, weight, bike, speed on foot, breaks, fatigue) and works out the power or speed from an average the user expects ("about 30 km/h at 100 kg"). Plans with what GPeeks works out and writes next to the route (route.gpeeks.json): arrival times, night, stages, climbs, surface, cut-off reserves and places of supply. Use when asked to put waypoints, checkpoints, cut-offs, sleep or meal stops into a GPX route, to find water, shops, food or lodging along it, to set start time, speed, pace, power or weight, to plan stops around the night, a cut-off or a climb, or to explain or check the GPeeks file format.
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

## Use the script

`add_waypoints.py` (next to this file) writes all of this correctly. Prefer it
to editing the XML by hand.

1. Write the waypoints as JSON, a list of objects:

   ```json
   [
     {"name": "Hotel Post", "kind": "lodging", "km": 282.0, "stop": 240},
     {"name": "CP1 Innsbruck", "kind": "checkpoint", "lat": 47.2654, "lon": 11.3928,
      "cutoff": "2027-07-24T12:00:00+02:00", "note": "stamp at the bar"}
   ]
   ```

   | key | meaning |
   | -- | -- |
   | `name` | required; the plain name, without times |
   | `kind` | one of the kinds below; default `other` |
   | `km` | distance along the track; the waypoint is put on the track there |
   | `lat`, `lon` | instead of `km`: the place itself, kept as given |
   | `cutoff` | latest time to be through, ISO 8601 **with UTC offset** |
   | `stop` | planned stay in **minutes** (sleep, meal) |
   | `note` | free text, goes to `<desc>` |
   | `hidden` | `true`: GPeeks lists the waypoint greyed and does not draw it on the map or in the elevation profile, and no stage ends at it. It is not written as a `<wpt>`, so no device shows it (see "Hidden waypoints"); default `false` |
   | `stage` | `true` or `false`: whether a row of GPeeks' table of stages ends here. Leave it out to go by the kind: checkpoints, food, lodging, camping, ferries and transport end a stage, the others do not. A hidden waypoint ends no stage, whatever `stage` says |

2. Run it. It writes the waypoints into the route file itself and changes
   nothing else of it: the track, the waypoints it has and GPeeks' settings stay
   as they are.

   ```bash
   python3 -I <this directory>/add_waypoints.py route.gpx waypoints.json
   # --out FILE writes a copy instead and leaves route.gpx alone;  --target plain, --lang en
   ```

3. Read its output: each waypoint with the kilometre it landed on. A waypoint
   more than 100 m off the track is flagged; more than 1 km off, GPeeks lists it
   as "off the track" ("abseits der Strecke") without distance or times. (1 km
   is GPeeks' default; the user can lower the limit in its settings.) Fix the
   coordinates rather than leaving those.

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
- Take cut-off times from the source in the event's local time and write the
  offset of that place and date (for example `+02:00` for Central European
  Summer Time).
- When the source gives a place name but no kilometre or coordinates, ask or
  look the place up; do not guess coordinates.
- "km" in a road book is often measured on another version of the route. If the
  track's length differs from the road book's, say so, and prefer coordinates.
- The file itself always has coordinates: a `km` is turned into the place on the
  track when the script runs, and GPeeks works out the distance again from that
  place. In GPeeks the user can still shift a waypoint along the track by typing
  a kilometre into "Position" in its editor, so a position that is a little off
  need not be redone here.

## Kinds

| `kind` | meaning | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
| -- | -- | -- | -- |
| `food` | restaurant, café, aid station | Food | Food |
| `water` | tap, fountain, cemetery | Water | Water |
| `shop` | supermarket, shop | Food | Convenience Store |
| `toilet` | toilet | Generic | Restroom |
| `lodging` | hotel, shelter, place to sleep | Lodging | Lodging |
| `camping` | campsite | Camping | Campground |
| `checkpoint` | control, checkpoint | Generic | Control |
| `summit` | pass, summit | Summit | Summit |
| `danger` | hazard, bad surface, closed road | Danger | Danger |
| `parking` | parking | Parking | Parking |
| `ferry` | ferry | Generic | Ferry |
| `transport` | train, bus, cable car, shuttle | Generic | Ground Transportation |
| `fuel` | petrol station | Food | Gas Station |
| `other` | anything else | Generic | Generic |

The Karoo's nine types, case-sensitive: Food, Water, Parking, Camping, Lodging,
Geocache, Summit, Generic, Danger. Any other text in `<sym>` or `<type>`, or one
of the two missing, and the Karoo drops the waypoint on import (tested December
2026).

## The format, for reading or editing by hand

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

- Waypoints stand before the first `<trk>` or `<rte>`. Child order as above (GPX
  schema).
- `gpeeks:waypoint` attributes, namespace `urn:gpeeks:gpx:1` declared on the
  element itself:
  - `kind`: required, from the table.
  - `cutoff`: ISO 8601 with offset, no fractional seconds.
  - `stop`: whole minutes.
  - `stage`: `"true"` or `"false"`: whether a stage ends at the waypoint in
    GPeeks' table of stages. Left out when the kind decides: `checkpoint`,
    `food` and `lodging` end a stage, the other kinds do not. Devices ignore it.
  - `label`: exactly what was appended to `<name>`, including the leading " · ".
    GPeeks removes it from the name on opening. Without `label`, the name is
    taken as it stands.
  - `sym`: the original symbol of a waypoint that came from another program.
- The name suffix exists because the Karoo shows nothing of an imported waypoint
  but its name. Cut-off first ("bis Sa. 12:00" / "by Sat 12:00"), then the stop
  ("Pause 4:00 h", "Pause 30 min"; from an hour on as h:mm). For a target other
  than the Karoo there is no suffix and no `label`.
- `<cmt>` repeats cut-off and stop as text ("Cut-off <ISO>; Stop <n> min").
  GPeeks reads each of them from there only when the extension does not give it.
- GPeeks works out kilometre, arrival time and buffer itself from the position;
  none of that is stored in the GPX file. A stop shifts all later times of day.
  What GPeeks works out is in the route info file, see below.
- To change a waypoint by hand, change the attribute **and** the name suffix,
  `label` and `<cmt>` together, or remove suffix and `label` both: GPeeks writes
  them again on its next save.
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
- `cutoff`, `stop`, `stage` and `sym` are as in `gpeeks:waypoint`. `stage` is
  kept and counts again once the waypoint is shown.
- The name is the plain one: no suffix, no `label`, and there is no `<cmt>`.
- In an attribute, also write a line break as `&#10;`.
- One element per hidden waypoint, each on one line and closed with `/>`.
- To hide a waypoint by hand, replace its `<wpt>` by such an element; to show
  it, the other way round. GPeeks does this when the waypoint is hidden or shown
  there and the file saved. Preserve the optional `xml` attribute: it contains
  the original `<wpt>` as UTF-8 Base64, with inherited namespace declarations.
  GPeeks uses it to retain links, times and foreign extensions when showing the
  waypoint again. When manually hiding an existing waypoint, include that
  original XML rather than discarding it.
- GPeeks has a setting to write all waypoints for the device ("Waypoints for the
  device": "All, the hidden ones too"; the default is only the shown ones). Then
  a hidden waypoint is a `<wpt>` with `hidden="true"` in `gpeeks:waypoint`, and
  devices show it. GPeeks reads both forms and writes the one its setting says
  on its next save. Do not write this form unless the user wants hidden
  waypoints on the device.
- With `add_waypoints.py`, `"hidden": true` writes this element.

## What GPeeks works out: the route info file

GPeeks works out from the route and its settings what is in no GPX file: when
the athlete is where, where it is dark, the stages, the climbs, the surface, and
the places of supply along the track. With its setting "Write the route's
figures to a file for AI agents" (Settings › General › Saving, off by default)
it writes all of it next to the route: `route.gpx` has `route.gpeeks.json`. This
file is for you: plan with it instead of guessing or working the numbers out
yourself.

Use it whenever a plan depends on time: where to sleep, whether a cut-off is
reached, which part of the route is in the night, whether a shop is open on
arrival, whether a long stop moves a pass or a descent into the dark. For
example: the `dark` list says the athlete climbs from km 310 to km 455 in the
night; a stop of four hours at the lodging at km 300 moves that part into the
morning, and the `reserve_s` at the next checkpoint says whether that can be
afforded.

1. Look for the file: next to the GPX file, or among the files attached to the
   chat.

2. Check that it belongs to the GPX file as it is now: its `sha256` is that of
   the GPX file's bytes (`shasum -a 256 route.gpx`). GPeeks writes it anew a
   second after it has taken over a change, so after `add_waypoints.py` or
   `set_settings.py` wait a few seconds and read it again, and compare once
   more. If the hash still differs, the route is not open in GPeeks, GPeeks
   asked whether to reload and was not answered, or the window has changes not
   yet saved: say so, and plan with the rule below rather than with the old
   times.

3. If the file is not there, say once that GPeeks can write it: the setting
   above, with the route open. Do not only state that it is missing; say what it
   gives: the times GPeeks shows, the night, the stages and climbs, the surface,
   and the places of supply on show. Then go on with what the GPX file and
   `set_settings.py` give.

Read it with a script and filter there; a long route has thousands of lines (a
kilometre each in `profile`, every place of supply). Do not print it whole.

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

Distances are kilometres along the track, heights and detours metres (`_m`),
durations seconds (`_s`), always, whatever the app shows. Times of day have the
offset of the track's time zone. What is not known is left out: without a start
there are no times of day, no `dark` and no `sun`.

| key | meaning |
| -- | -- |
| `track`, `sha256` | the GPX file the numbers belong to, and the SHA-256 of its bytes then |
| `settings` | what the estimate ran on, with the names of `gpeeks:settings` (below); for a file without settings, those GPeeks took for it |
| `surface_known` | whether GPeeks has the surface; if not, its estimate takes asphalt everywhere |
| `surface_hint` | only when the surface is not known: why, and what the user can do in GPeeks to have it |
| `totals` | length, ascent, descent, lowest and highest point; moving time, breaks, planned stops, time from start to finish, the finish as a time of day, moving time at night; `cutoff` when the finish closes, with `reserve_s` and `reserve` as at a waypoint |
| `profile` | every kilometre and the finish: height and moving time from the start |
| `waypoints` | every waypoint, those off the track last (`off_track` instead of `km`); `hidden`; `ends_stage`; `elapsed_s` and `arrival` on getting there; `stop_s` and `departure` where it has a stop; `cutoff` with `reserve_s` and `reserve`: `late` misses it, `tight` is less than a tenth of the time on the road (at least 15 minutes) ahead of it |
| `stages` | as GPeeks' table of stages: the waypoint each ends at (or `finish`), ascent, descent, moving time, moving time at night, the time on getting to its end |
| `climbs`, `descents` | `grade` the average, `max_grade` the steepest 200 m, `category` 4 to 1 or 0 for hors catégorie, `same_as` the first time over the same road; moving time, and the times of day at the foot and the end |
| `dark` | where the athlete is in `twilight` (sun between −0.833° and −6°) or in the `night` (below −6°, a light is needed); the rest is daylight |
| `sun` | every `sunset` and `sunrise` on the way, at a stop too |
| `surface` | `asphalt`, `cobbles`, `compacted`, `gravel`, `dirt`, `unknown`, where GPeeks has it |
| `supply` | only while GPeeks suggests supply points: the kinds and the distance from the track chosen there, and the places on show (below) |

### When the surface is not known

GPeeks works out the surface only from OpenStreetMap data already on the Mac and
downloads nothing unasked. Without that data `surface_known` is `false`, the
estimate takes asphalt everywhere, and `surface_hint` says what the user can do.
Ask the user to load it only when the surface matters for what you are asked: a
route with gravel or trails, where asphalt everywhere makes the times too short,
or a question about the ground itself. Then say what to do: choose Surface among
the colours in GPeeks' toolbar and agree to download the map data; GPeeks then
writes the file anew with the surface and the times that follow from it. For a
road route, or when the times need not be exact, go on without it.

### Working the times out after a change

When you change stops or the breaks per hour, work the new times out yourself by
GPeeks' own rule rather than waiting for the file:

```text
elapsed = moving_s · (1 + pause / 60) + stop_s of every waypoint before this place
arrival = start + elapsed
```

`moving_s` is read from `profile` between the two kilometres around the place;
`pause` and `start` are in `settings`. A stop counts from its waypoint on: the
arrival there is before it, the departure after it. A changed time also moves
`dark` and `sun` (a stop in the evening can move a climb into the night): look
at the new arrivals against them, and read the file again once GPeeks has
written it. What changes the moving time itself (power, weight, bike, the speed
on foot) needs GPeeks or `set_settings.py` to work it out again.

### Places of supply

GPeeks finds water, shops, petrol stations, food, lodging and toilets along a
track in OpenStreetMap and shows them as suggestions. While "Suggest supply
points" is switched on in its toolbar, the file has them under `supply`.

When the user asks for places of supply along the route ("where do I get water",
"a shop about every 80 km", "what is open in the night"):

1. If the file has `supply`, plan with it. It has every place with its
   kilometre, and nothing has to be looked up.

2. If it has none, or there is no file, say once that GPeeks can give them:
   switch on "Suggest supply points" in the toolbar with the kinds wanted, and
   the setting above. Offer to look the places up on the web or a map instead,
   and do what the user chooses.

   Do not only state that they are missing. Explain why GPeeks' places are the
   better way, so that the user can choose, and give these reasons:

   - The data is already there. GPeeks has fetched these places from
     OpenStreetMap for its own map, for the whole track; the file is that same
     data written out. Searching again repeats work that is done.
   - Searching yourself takes much longer: a long route is many queries along
     the track, and each place found still needs its kilometre on the track and
     its detour worked out.
   - The file has more than a search gives: the opening hours and, with a start
     time set, whether a place is open when the athlete gets there by GPeeks'
     estimate.
   - The places are the very ones GPeeks shows on the map, so the waypoints
     match what the user sees there. A search of your own may find others or
     miss some.

Do not mention them or the setting when the user did not ask for places found
along the route, for example when they bring their own list or a road book.

| key | meaning |
| -- | -- |
| `kinds`, `reach_m` | what GPeeks was set to show: the kinds, and how many metres from the track at most |
| `km` | kilometres along the track to the point nearest to the place |
| `offset_m` | metres from that point to the place: the detour one way, as the crow flies |
| `kind` | one of the kinds above |
| `name` | left out where OpenStreetMap has none (many taps and toilets) |
| `rank` | 1 to 4, how much there is to get: a supermarket of a chain is 4, a kiosk 1 |
| `hours` | OpenStreetMap's `opening_hours`, as written there; left out when unknown |
| `arrival`, `open` | when the athlete is there by GPeeks' estimate, and whether it is open then; only with a start, and `open` only where the hours say |
| `osm` | the object in OpenStreetMap: `https://www.openstreetmap.org/<osm>` |

- The places are what GPeeks showed when the file was written: only the `kinds`
  and `reach_m` chosen there, without the places that are waypoints already. If
  the user asks for a kind that `kinds` does not have, say that it has to be
  switched on in GPeeks, or look those up yourself.
- Do not add all of them. Pick by what the user asks for: the gaps between
  places, a higher `rank`, a small `offset_m`, `open` true. Where `open` is
  missing the hours are not known; say so for a stop the plan depends on, such
  as the last water before a long gap. After you add stops, the arrivals of the
  places after them move: work them out by the rule above before relying on
  `open`.
- Add the picked ones with `add_waypoints.py`: `lat` and `lon` (not `km`), the
  `kind`, the `name` (without one, a plain word for the kind, such as "Water"),
  and the `hours` as `note`. That is what GPeeks does when a suggestion is taken
  over there.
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
        bike="gravel" maxspeed="45" pause="5" fatigue="1" offset="-1"/>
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
- Each file has its own; nothing of this is shared between files. A missing
  attribute of the estimate is filled with what was last used in the app;
  without `start` the file has no start.
- `add_waypoints.py` leaves this element alone. Keep it, and the `gpeeks:hidden`
  elements next to it, when editing a file by hand.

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

| option | meaning |
| -- | -- |
| `--start` | planned start, ISO 8601 **with UTC offset** of the place and date; turns day and night on |
| `--daynight on\|off` | whether day and night are shaded in the profile (needs a start) |
| `--cutoff` | when the finish closes, ISO 8601 **with UTC offset**; `--cutoff none` takes it out |
| `--sport` | `cycling`, `hiking` or `running`. A change of sport takes the numbers of the other sport out of the file, `pause`, `fatigue` and `offset` too: give them anew |
| `--power` | cycling: average power while riding, in watts, at the start of the ride |
| `--flatspeed` | on foot: the speed on flat, firm ground, in km/h, at the start |
| `--climbrate` | on foot: the most height gained in an hour, in metres (hikers know this figure: "I do 400 metres an hour") |
| `--pace` | on foot, instead of `--flatspeed`: the same as the time a kilometre takes, `M:SS`. GPeeks shows a runner's speed on the flat this way; the file has km/h either way |
| `--speed` | instead of `--power` or `--flatspeed`: the average **while moving**, in km/h, that the user expects over this route; the power, or on foot the speed on the flat, is worked out |
| `--mass` | cycling: system weight in kg: rider, bike and luggage together |
| `--bike` | cycling: `road`, `gravel`, `loaded` (touring bike, bikepacking), `mountain`: sets air drag and rolling resistance |
| `--maxspeed` | cycling: fastest the rider lets the bike run downhill, km/h (beyond −8 % GPeeks takes 70 % of it) |
| `--pause` | minutes stopped per hour in motion, on top of the stops planned at waypoints |
| `--fatigue` | per cent of the starting power, on foot of the starting speed, lost per hour in motion, down to 60 % at most |
| `--offset` | km/h added to the speed on every stretch, e.g. `-1` when the estimate runs a little fast; `--offset=-1` for a negative one |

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

The script does not know the surface. GPeeks does, where it has OpenStreetMap's
data for the region, and lets rougher ground roll harder: on a route that is
mostly gravel its own moving time is longer than the one printed here (about a
tenth on Unbound Gravel), and a power found with `--speed` gives a lower average
there. Say so when the route is not on asphalt. On foot the surface matters
less: GPeeks takes a twentieth of the speed on gravel and a tenth on dirt.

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
