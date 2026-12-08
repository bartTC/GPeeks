---
name: gpeeks-waypoints
description: Add or edit waypoints in a GPX file so that GPeeks (Martin's macOS GPX viewer for ultracycling) and a Hammerhead Karoo read them - food, water, lodging, checkpoints, with cut-off times, planned stops and a lock against moving them. Also covers the settings GPeeks keeps in the file itself (start time, day and night, rider and bike for the time estimate). Use when asked to put waypoints, checkpoints, cut-offs, sleep or meal stops from a road book, event manual, list or table into a GPX route, to set the start time of an event in a GPX file, or to explain or check the GPeeks file format.
---

# GPeeks waypoints in a GPX file

GPeeks keeps everything in plain GPX 1.1. A waypoint is a `<wpt>` with three layers:

1. `<name>`: what a device shows.
2. `<sym>` and `<type>`: the device's own name for the kind of place. The Hammerhead Karoo
   imports a waypoint only if both are exactly one of its nine types.
3. `<extensions><gpeeks:waypoint …/></extensions>`: what the waypoint is to GPeeks. On
   opening a file this wins over the other two.

## Use the script

`add_waypoints.py` (next to this file) writes all of this correctly. Prefer it to editing
the XML by hand.

1. Write the waypoints as JSON, a list of objects:

   ```json
   [
     {"name": "Hotel Post", "kind": "lodging", "km": 282.0, "stop": 240},
     {"name": "CP1 Innsbruck", "kind": "checkpoint", "lat": 47.2654, "lon": 11.3928,
      "cutoff": "2027-07-24T12:00:00+02:00", "note": "stamp at the bar"}
   ]
   ```

   | key | meaning |
   |---|---|
   | `name` | required; the plain name, without times |
   | `kind` | one of the kinds below; default `other` |
   | `km` | distance along the track; the waypoint is put on the track there |
   | `lat`, `lon` | instead of `km`: the place itself, kept as given |
   | `cutoff` | latest time to be through, ISO 8601 **with UTC offset** |
   | `stop` | planned stay in **minutes** (sleep, meal) |
   | `note` | free text, goes to `<desc>` |
   | `locked` | `true`: GPeeks does not let the waypoint be dragged to another place until it is unlocked there; default `false` |
   | `hidden` | `true`: GPeeks lists the waypoint greyed and does not draw it on the map or in the elevation profile; default `false` |

2. Run it. It never changes the track and by default writes a new file next to the route:

   ```bash
   python3 -I <this directory>/add_waypoints.py route.gpx waypoints.json
   # -> route-waypoints.gpx;  --out FILE or --in-place to choose;  --target plain, --lang en
   ```

3. Read its output: each waypoint with the kilometre it landed on. A waypoint more than
   100 m off the track is flagged; more than 1 km off, GPeeks lists it as "off the track"
   ("abseits der Strecke") without distance or times. (1 km is GPeeks' default; the user
   can lower the limit in its settings.) Fix the coordinates rather than leaving those.

4. Check the result with `xmllint --noout`, and tell the user which file to open.

Working rules:

- Do not overwrite the user's route unless they ask (`--in-place`); keep the original.
- The script adds waypoints; it does not remove or merge. If the file already has some of
  them, say so instead of adding duplicates.
- Take cut-off times from the source in the event's local time and write the offset of
  that place and date (for example `+02:00` for Central European Summer Time).
- Lock (`"locked": true`) what has a fixed place given by the event, such as checkpoints
  with their cut-offs, when the coordinates are from the source; leave unlocked what the
  user may still want to adjust on the map. If unsure, do not lock.
- When the source gives a place name but no kilometre or coordinates, ask or look the
  place up; do not guess coordinates.
- "km" in a road book is often measured on another version of the route. If the track's
  length differs from the road book's, say so, and prefer coordinates.

## Kinds

| `kind` | meaning | Karoo `<sym>`/`<type>` | plain `<sym>`/`<type>` |
|---|---|---|---|
| `food` | restaurant, café, aid station | Food | Food |
| `water` | tap, fountain, cemetery | Water | Water |
| `shop` | supermarket, petrol station | Food | Convenience Store |
| `toilet` | toilet | Generic | Restroom |
| `lodging` | hotel, shelter, place to sleep | Lodging | Lodging |
| `camping` | campsite | Camping | Campground |
| `checkpoint` | control, checkpoint | Generic | Control |
| `summit` | pass, summit | Summit | Summit |
| `danger` | hazard, bad surface, closed road | Danger | Danger |
| `parking` | parking | Parking | Parking |
| `other` | anything else | Generic | Generic |

The Karoo's nine types, case-sensitive: Food, Water, Parking, Camping, Lodging, Geocache,
Summit, Generic, Danger. Any other text in `<sym>` or `<type>`, or one of the two missing,
and the Karoo drops the waypoint on import (tested December 2026).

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

- Waypoints stand before the first `<trk>` or `<rte>`. Child order as above (GPX schema).
- `gpeeks:waypoint` attributes, namespace `urn:gpeeks:gpx:1` declared on the element itself:
  - `kind`: required, from the table.
  - `cutoff`: ISO 8601 with offset, no fractional seconds.
  - `stop`: whole minutes.
  - `locked`: `"true"` when the waypoint is locked: in GPeeks its marker cannot be dragged
    until the lock in its editor is opened. Left out when not locked. Devices ignore it.
  - `hidden`: `"true"` when the waypoint is hidden in GPeeks: it stays in the list, greyed,
    but is not drawn on the map or in the elevation profile. Left out when shown. Devices
    ignore it and show the waypoint.
  - `label`: exactly what was appended to `<name>`, including the leading " · ". GPeeks
    removes it from the name on opening. Without `label`, the name is taken as it stands.
  - `sym`: the original symbol of a waypoint that came from another program.
- The name suffix exists because the Karoo shows nothing of an imported waypoint but its
  name. Cut-off first ("bis Sa. 12:00" / "by Sat 12:00"), then the stop ("Pause 4:00 h",
  "Pause 30 min"; from an hour on as h:mm). For a target other than the Karoo there is no
  suffix and no `label`.
- `<cmt>` repeats cut-off and stop as text ("Cut-off <ISO>; Stop <n> min"). GPeeks reads
  each of them from there only when the extension does not give it. It also reads a part
  "Kind <kind>" there, which files of older versions carry; do not write it.
- GPeeks works out kilometre, arrival time and buffer itself from the position; none of
  that is stored. A stop shifts all later times of day.
- To change a waypoint by hand, change the attribute **and** the name suffix, `label` and
  `<cmt>` together, or remove suffix and `label` both: GPeeks writes them again on its next save.
- Escape `&`, `<`, `>` in text and also `"` in attributes.

## The file's own settings

GPeeks also keeps a few settings in the file, so that it opens again as it was left: one
element in the `<extensions>` of `<metadata>`, in the same namespace.

```xml
<metadata>
  <extensions>
    <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
        daynight="true" power="150" mass="90" bike="gravel" maxspeed="45" pause="5" fatigue="1"/>
  </extensions>
</metadata>
```

- `start`: the planned start, ISO 8601 with offset; `daynight`: whether day and night are shown.
- What the time estimate assumes: `power` (W), `mass` (kg, rider with bike and luggage),
  `bike` (`road`, `gravel`, `loaded`, `mountain`), `maxspeed` (km/h downhill), `pause`
  (minutes stopped per hour of riding), `fatigue` (per cent of power lost per hour).
- An attribute that is missing leaves that setting as the app has it.
- `add_waypoints.py` leaves this element alone. Keep it when editing a file by hand; set
  `start` there when the user gives the start time of the event.
