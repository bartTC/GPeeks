# Hammerhead Karoo: waypoint types

How waypoint types travel between GPeeks and a Hammerhead Karoo: what the
Hammerhead dashboard offers, what its GPX import keeps, and what GPeeks reads
and writes.

What is said here of the dashboard and the Karoo is how they behaved on 8
December 2026, found by trying them. Hammerhead has documented none of it and
can change it at any time: when the Karoo behaves otherwise, try again and bring
this document up to date.

For planning, the GPeeks-to-Karoo mapping below is the one that matters: shops
and gas stations appear as Food; checkpoints, toilets and ferries as Generic.
The dashboard’s export loses waypoints and heights, so it does not replace the
original GPX file. These are recorded observations from the date above, not a
compatibility guarantee.

## From GPeeks to the Karoo

What GPeeks writes into `<sym>` and `<type>` for the Karoo
(`WaypointKind.gpxName(for:)` in `Sources/GPeeks/Waypoints.swift`), and so what
arrives on the device. Only names the import keeps are used. The kind itself is
written beside it in `gpeeks:waypoint`, so GPeeks gets it back when it reads the
file again.

| GPeeks kind | Written and shown on the Karoo as |
| ----------- | --------------------------------- |
| Food        | Food                              |
| Shop        | Food                              |
| Gas Station | Food                              |
| Water       | Water                             |
| Lodging     | Lodging                           |
| Camping     | Camping                           |
| Summit      | Summit                            |
| Danger      | Danger                            |
| Parking     | Parking                           |
| Ferry       | Generic                           |
| Transport   | Generic                           |
| Checkpoint  | Generic                           |
| Toilet      | Generic                           |
| Other       | Generic                           |

Control would suit a checkpoint better, Restroom a toilet, Convenience Store a
shop, Gas Station a petrol station, Ferry a ferry and Transit Center a train or
bus, but the import drops them.

## What the Karoo exports

The dashboard's GPX export has no waypoints, whatever their type, and no
heights, and it simplifies the track. A straight 10 km line of 201 track points
with 35 waypoints, each given a type in the dashboard, comes back as the name
and two track points, the ends of the line: no `<wpt>`, no `<ele>`, and the
points in between gone.

So nothing set in the dashboard comes back to GPeeks through GPX, and a file
should not be passed through the Karoo and back: waypoints, heights and track
points are lost.

## What the import keeps

The dashboard's GPX import keeps a waypoint only if its `<sym>` and `<type>` are
one of nine names, written exactly so, with the capital letter: Food, Water,
Parking, Camping, Lodging, Geocache, Summit, Generic, Danger. A waypoint with
any other name is dropped.

- Eight of the menu's texts are among them: Camping, Food, Generic, Geocache,
  Lodging, Parking, Summit, Water. Each arrives with its symbol. The other 27
  are dropped, among them Caution, Control, Aid Station, Restroom and
  Convenience Store.
- "Danger" is not in the menu, where the entry is "Caution", but the import
  takes it.
- The internal values (`aid_station`, `food` …, all lower case) are dropped, all
  35 of them, `food` and `generic` too.

## The dashboard's types

The 35 types the Hammerhead dashboard offers for a waypoint (POI) when editing a
route: the entries of its "Type" menu, taken from the page's HTML, in the menu's
order.

| Value               | Shown as          | A GPX waypoint with this name arrives as | GPeeks reads it as |
| ------------------- | ----------------- | ---------------------------------------- | ------------------ |
| `aid_station`       | Aid Station       | dropped                                  | Checkpoint         |
| `atm`               | ATM               | dropped                                  | Other              |
| `auto_lap`          | Auto Lap          | dropped                                  | Other              |
| `bar`               | Bar               | dropped                                  | Food               |
| `bike_parking`      | Bike Parking      | dropped                                  | Parking            |
| `bike_share`        | Bike Share        | dropped                                  | Other              |
| `bike_shop`         | Bike Shop         | dropped                                  | Shop               |
| `camping`           | Camping           | Camping (tent)                           | Camping            |
| `caution`           | Caution           | dropped                                  | Danger             |
| `coffee`            | Coffee            | dropped                                  | Food               |
| `control`           | Control           | dropped                                  | Checkpoint         |
| `convenience_store` | Convenience Store | dropped                                  | Shop               |
| `ferry`             | Ferry             | dropped                                  | Ferry              |
| `first_aid`         | First Aid         | dropped                                  | Checkpoint         |
| `food`              | Food              | Food (knife and fork)                    | Food               |
| `gas_station`       | Gas Station       | dropped                                  | Gas Station        |
| `generic`           | Generic           | Generic (dot)                            | Other              |
| `geocache`          | Geocache          | Geocache (box)                           | Other              |
| `hospital`          | Hospital          | dropped                                  | Other              |
| `library`           | Library           | dropped                                  | Other              |
| `lodging`           | Lodging           | Lodging (bed)                            | Lodging            |
| `monument`          | Monument          | dropped                                  | Other              |
| `park`              | Park              | dropped                                  | Other              |
| `parking`           | Parking           | Parking (car)                            | Parking            |
| `rest_stop`         | Rest Stop         | dropped                                  | Food               |
| `restroom`          | Restroom          | dropped                                  | Toilet             |
| `shopping`          | Shopping          | dropped                                  | Shop               |
| `shower`            | Shower            | dropped                                  | Other              |
| `summit`            | Summit            | Summit (peak with flag)                  | Summit             |
| `swimming`          | Swimming          | dropped                                  | Other              |
| `trailhead`         | Trailhead         | dropped                                  | Other              |
| `transit_center`    | Transit Center    | dropped                                  | Transport          |
| `viewpoint`         | Viewpoint         | dropped                                  | Other              |
| `water`             | Water             | Water (bottle)                           | Water              |
| `winery`            | Winery            | dropped                                  | Food               |

- **Value** is the entry's `data-value`, the name the dashboard uses internally.
  **Shown as** is the text in the menu.
- **A GPX waypoint with this name arrives as:** what the dashboard shows after
  importing a GPX file in which a waypoint has the menu's text in `<sym>` and
  `<type>`. "Dropped" means the waypoint is not there at all after the import.
- **GPeeks reads it as:** the kind that `WaypointMapping`
  (`Sources/GPeeks/WaypointMapping.swift`) makes of this word in a file's
  `<sym>` or `<type>`. A Karoo export never has them, since it has no waypoints
  at all (see below); they can come from other programs.

## What others found

The thread "Feature request: POI import by any .gpx file" in Hammerhead's
community forum
(<https://support.hammerhead.io/hc/en-us/community/posts/360038374193?page=2>)
has the same result from other users, found around July 2026. Hammerhead itself
has not confirmed a list.

- Krzysztof: the dashboard imports `<wpt>` only if both `<type>` and `<sym>` are
  present and are one of the types, case-sensitive. His list had eight; Marcin
  Gryszkalis added Water, which makes the nine above.
- Marcin Gryszkalis: the value in `<sym>` need not be the same as in `<type>`;
  it "can be Generic". Not tried here: whether `<sym>` may be any text, and so
  whether only `<type>` decides.
- Routes synced from Ride with GPS bring their POIs, by a way of their own and
  not through GPX; one user reports the same for Strava (a water POI arrived).
  The dashboard's 35 types look like those of Ride with GPS.
- Karoo software 1.579.2220 gave extensions the POIs along a route.
- Tools that rewrite a GPX file for the import:
  <https://mendalka.github.io/gpx-poi-karoo-app/> (maps some 65 names of other
  planners to the nine) and the `--karoo` option of KomootGPX
  (<https://github.com/timschneeb/KomootGPX/pull/31>).

## Open

- Whether the dashboard has another export that keeps the waypoints.
