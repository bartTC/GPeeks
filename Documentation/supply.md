# Places of supply and opening hours

Find water, shops, food and lodging along your route, and check whether they are
expected to be open when you arrive. Choose the kinds of places and how far from
the track to search in the supply panel; water, shops and gas stations are
selected initially.

Places are **suggestions**. They become part of your GPX file only when you take
them over as waypoints. Their distance from the track is a straight line, not a
detour route: a nearby shop may be across a river.

Set a start time to see arrival times and opening status. **Unknown** does not
mean open, and “Only open on arrival” keeps places whose status is unknown.
Missing or outdated OpenStreetMap data can affect both places and hours; public
holidays are not checked.

First come the distances, gaps and opening status used for planning. The later
sections describe data selection, supported opening-hour rules and what an
assistant is given.

## Where a place is along the track

- **Kilometre**: the distance of the track point nearest to the place.
- **Distance from the track**: from that point to the place, as the crow flies.
  It is not the way there: a shop 200 m off can be across a river.
- The panel offers 100 m, 300 m, 500 m and 1 km; 300 m unless changed.

A place has one kilometre. On a track that passes it twice, it is listed at the
nearer pass only.

A suggestion within about 50 m of a waypoint of the file is not shown: it has
been taken over, or the athlete knew of it already.

## The longest gap

The panel says which part of the track is the longest without a place of the
chosen kinds. The suggestions on show count, and so do the file's own waypoints
of those kinds; the start and the finish are the ends. With a start time it also
says when the athlete is in that gap.

## Open on arrival

With a start time, each suggestion has the time the athlete gets there
([Times of day, daylight and stages](times-and-daylight.md)) and one of three
answers:

- **open**: the opening hours were read and say so;
- **closed**: they were read and say so;
- **unknown**: the place has no `opening_hours`, or GPeeks cannot read it.

"Only open on arrival" takes away the places known to be closed. Those of which
nothing is known stay.

The time is that of arriving. A stop planned at the place is not looked at: a
shop that closes ten minutes after the athlete arrives is open.

## How wrong it can be

- A place that is not in OpenStreetMap is not found; one that has closed for
  good may still be there.
- Opening hours in OpenStreetMap are often missing and sometimes out of date.
- The map data on the Mac is as old as its download.

## Where they come from

From the same OpenStreetMap extracts on the Mac that the surface is read from
(see [Surface](surface.md) for how they are chosen and downloaded). The track is
never sent anywhere.

All places within 1 km of the track are read, once, and kept
(`~/Library/Caches/GPeeks/supply`). What the panel chooses, kinds and distance,
only picks from them, so changing it reads nothing anew.

A place is a node, or a way such as the outline of a building: then it lies at
the middle of the way's nodes.

## What counts as what

A place whose `access` is `private` or `no` is left out. Else the first row that
fits decides:

| Kind        | Tags                                                                                                                 |
| ----------- | -------------------------------------------------------------------------------------------------------------------- |
| Water       | `amenity=drinking_water` or `water_point`; `amenity=fountain` with `drinking_water=yes`                              |
| Gas station | `amenity=fuel`                                                                                                       |
| Toilet      | `amenity=toilets`                                                                                                    |
| Food        | `amenity=` `restaurant`, `cafe`, `fast_food`, `pub`, `biergarten`, `ice_cream`, `food_court`                         |
| Shop        | `shop=` `supermarket`, `convenience`, `general`, `bakery`, `kiosk`, `greengrocer`, `farm`, `deli`                    |
| Lodging     | `tourism=` `hotel`, `motel`, `guest_house`, `hostel`, `alpine_hut`, `wilderness_hut`                                 |
| Water       | `man_made=water_tap` unless `drinking_water=no`; `natural=spring` or `man_made=water_well` with `drinking_water=yes` |

The panel offers these six kinds; water, shops and gas stations are switched on
at first.

A spring or a well counts only where OpenStreetMap says its water can be drunk.
A fountain without that tag is an ornament.

### Rank

OpenStreetMap knows no size, but it knows a supermarket from a kiosk. Each place
has a rank from 1 to 4, and where flags lie on each other on the map, the one of
the higher rank is on top:

- 3 for a supermarket, 2 for a convenience or general store, a gas station, a
  restaurant or a fast food place, 1 for everything else;
- one more for a place with a `brand`, which says that it is one of a chain.

## Opening hours

`opening_hours` is a small language of its own. GPeeks reads the part of it that
most places use, and nothing else: a text with anything it does not know is not
read at all, and the place counts as unknown. Nothing is claimed that may be
wrong.

What is read:

| Written                             | Means                                                                |
| ----------------------------------- | -------------------------------------------------------------------- |
| `24/7`                              | always open                                                          |
| `08:00-18:00`                       | every day                                                            |
| `Mo-Fr 08:00-18:00`                 | a range of days; `Sa-Mo` runs over the end of the week               |
| `Mo,We,Fr 08:00-12:00`              | single days                                                          |
| `Mo-Fr 08:00-12:00,14:00-18:00`     | several times on a day                                               |
| `Fr 18:00-02:00`                    | past midnight: until 2 o'clock on Saturday                           |
| `Su off`, `Su closed`               | closed on that day                                                   |
| `Mo-Sa 08:00-20:00; Su 10:00-16:00` | rules after a `;`: a later rule replaces an earlier one for its days |
| `Mo-Fr 08:00-12:00, Sa 09:00-13:00` | a comma before a day: the rule adds to those before it               |

- A rule for public holidays alone (`PH off`) is left out, since GPeeks does not
  know which days are holidays. On a holiday the place is taken to be open as on
  that day of the week.
- Not read, so that the whole text is unknown: months and dates (`Apr-Oct`),
  weeks, `sunrise` and `sunset`, open ends (`08:00+`), comments in quotes, `||`,
  and whatever else is not in the table.
- Times are those of the time zone of the track.

`GPeeks --hours "Mo-Fr 08:00-18:00; Sa 09:00-13:00"` prints a week as GPeeks
reads it, or "not read". `GPeeks --supply file.gpx` prints what was found along
a file, and the opening hours it could not read.

## The places for an assistant

An assistant connected to GPeeks asks for the places with the tool
`find_supply`. It answers from everything GPeeks found for the track, up to the
1000 m it looks, whatever kinds and distance the panel shows, and leaves out the
places that are waypoints already. With a start it says when the athlete is at
each place and whether it is open then. See
[GPeeks and an AI assistant: the MCP server](mcp-server.md).

## Code reference

`SupplyLoader` is in `Sources/GPeeks/Supply.swift`, `OSMFile` in
`Sources/GPeeks/OSMData.swift`, and `OpeningHours` in
`Sources/GPeeks/OpeningHours.swift`.
