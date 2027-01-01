---
summary: >-
  How GPeeks finds water, shops and other places of supply along a route, and
  how it estimates the longest gap between them.
---

# Places of supply and opening hours

GPeeks suggests places within a chosen distance of the track. The initial
selection is water, shops and gas stations within 500 m. Pinning a category
keeps it visible without changing the selection. An unpinned category stays
visible as long as it is selected.

Places are **suggestions**. They become part of the GPX file only when they are
taken over as waypoints. Their distance from the track is a straight line, not a
detour route: a nearby shop may be across a river.

OpenStreetMap hours can be missing or out of date. They never exclude a
suggestion or change the longest gap. Each suggestion links to Google Maps to
check the hours. An adopted waypoint keeps the OpenStreetMap hours in its note
when available.

## Where a place is along the track

- **Distance along the track**: the distance from the start to the track point
  nearest to the place, in kilometres.
- **Distance from the track**: the straight line from that point to the place.
  It is not the way there: a shop 200 m off can be across a river.
- Choose a reach of 100 m, 500 m, 1 km, 5 km, 10 km or 25 km. GPeeks includes
  places at exactly that distance. A saved choice of 300 m now uses 500 m.

A place has one distance along the track. On a track that passes it twice, it is
listed at the nearer pass only.

A suggestion is left out when it lies within about 50 m of a waypoint of the
file, both north–south and east–west: it has been taken over, or the athlete
knew of it already.

## The longest gap

The longest gap is the longest part of the track without a place of the chosen
kinds. The start and the finish are its ends. The suggestions on show count:
those of the chosen kinds within reach and outside the area around a waypoint.
The file's own waypoints count when their type matches a selected category.
Campsites and caravan sites both use the Camping waypoint type. Lodging, huts
and shelters all use Lodging. For example, a search for huts also counts
existing Lodging waypoints, even if they are hotels. A waypoint off the track
has no distance along it and does not count.

With a start time GPeeks also shows the clock times at which the athlete reaches
the two ends of the gap.

## Open on arrival

With a start time, GPeeks estimates the [arrival time](times-and-daylight.md) at
each suggested stop. For a connected assistant, `find_supply` also interprets
the recorded hours at that time. Public holidays are not checked. The possible
results are

- **open**: the opening hours were read and say so;
- **closed**: they were read and say so;
- **unknown**: the place has no `opening_hours`, or GPeeks cannot read it.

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

GPeeks searches at least 1 km on either side of the track. For 5 km, 10 km and
25 km it also checks for neighbouring map regions near the edge of the search
area. It asks before downloading missing map data. A small region between the
sample points can be missed.

GPeeks keeps the search distance and results for all categories in
`~/Library/Caches/GPeeks/supply`. Choosing a shorter distance or changing
categories reuses these results. A wider search reads the map data again.

A place is a node, or a way such as the outline of a building: then it lies at
the average position of the way's nodes that were read; nodes outside the area
read do not count. A site mapped only as a relation is not found.

## Matching OpenStreetMap tags to kinds

A place whose `access` is `private` or `no` is left out. Else the first entry
that fits decides:

**Kind**

: **Tags**

Water

: `amenity=drinking_water` or `water_point`; `amenity=fountain` with
`drinking_water=yes`

Gas station

: `amenity=fuel`

Toilet

: `amenity=toilets`

Shelter

: `amenity=shelter` unless `shelter_type=public_transport`

Food

: `amenity=` `restaurant`, `cafe`, `fast_food`, `pub`, `biergarten`,
`ice_cream`, `food_court`

Shop

: `shop=` `supermarket`, `convenience`, `general`, `bakery`, `kiosk`,
`greengrocer`, `farm`, `deli`

Lodging

: `tourism=` `hotel`, `motel`, `guest_house`, `hostel`

Hut

: `tourism=alpine_hut` or `wilderness_hut`

Campsite

: `tourism=camp_site` or `caravan_site` unless `tents=no`

Caravan site

: `tourism=caravan_site` or `camp_site` unless `caravans=no`

Water

: `man_made=water_tap` unless `drinking_water=no`; `natural=spring` or
`man_made=water_well` with `drinking_water=yes`

A water tap marked `drinking_water=no` matches no row, so it is not a place.

A site can match both overnight camping categories. With both selected the site
counts once, under its OpenStreetMap tourism type. A missing restriction does
not guarantee that the site accepts tents or caravans.

A spring, a well or a fountain counts only where OpenStreetMap says its water
can be drunk (`drinking_water=yes`).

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

**Written**

: **Means**

`24/7`

: always open

`08:00-18:00`

: every day

`Mo-Fr 08:00-18:00`

: a range of days; `Sa-Mo` runs over the end of the week

`Mo,We,Fr 08:00-12:00`

: single days

`Mo-Fr 08:00-12:00,14:00-18:00`

: several times on a day

`Fr 18:00-02:00`

: past midnight: until 2 o'clock on Saturday

`Su off`, `Su closed`

: closed on that day

`Mo-Fr 08:00-18:00; Fr 10:00-14:00`

: after a `;`, a later rule replaces the earlier one for its days: Monday to
Thursday 08:00 to 18:00, and on Friday only 10:00 to 14:00

`Mo-Fr 08:00-12:00, Fr 14:00-18:00`

: a comma before a day starts a rule that adds to the rules before it, so Friday
has both spans. With `;` instead, Friday would have only 14:00-18:00.

- A rule for public holidays alone (`PH off`) is left out, since GPeeks does not
  know which days are holidays; the other rules of the text are read. On a
  holiday the rules of its day of the week apply.
- Not read, so that the whole text is unknown: months and dates (`Apr-Oct`),
  weeks, `sunrise` and `sunset`, open ends (`08:00+`), comments in quotes, `||`,
  and whatever else is not listed above.
- Times are those of the time zone of the route, the one at its start (see
  [The time zone](times-and-daylight.md#the-time-zone)).

`GPeeks --hours "Mo-Fr 08:00-18:00; Sa 09:00-13:00"` prints a week as GPeeks
reads it, or "not read". `GPeeks --supply file.gpx` prints what was found along
a file, and the opening hours it could not read.

## The places for an assistant

An assistant connected to GPeeks asks for the places with the tool
`find_supply`. The tool takes its own choice: the kinds (water, shop and gas
station unless given), the reach (500 m unless given, 25 km at most), a minimum
rank and a range along the track. It answers from the places GPeeks has found
for the track and leaves out the places near a waypoint, as above. With a start
it gives the estimated arrival and the status according to the recorded hours.
The category is `kind` and the type for a saved waypoint is `waypoint_kind`. If
the request goes beyond the last search, the answer asks for a wider search in
the app. See [GPeeks and an AI assistant: the MCP server](mcp-server.md).

## Code reference

`SupplyLoader` is in `Sources/GPeeks/Supply.swift`, `OSMFile` in
`Sources/GPeeks/OSMData.swift`, and `OpeningHours` in
`Sources/GPeeks/OpeningHours.swift`.
