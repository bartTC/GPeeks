# Hammerhead Karoo: waypoint types

How waypoint types travel between GPeeks and a Hammerhead Karoo: what the Hammerhead dashboard offers, what its GPX import keeps, and what GPeeks reads and writes.

## The dashboard's types

The 35 types the Hammerhead dashboard offers for a waypoint (POI) when editing a route: the entries of its "Type" menu, taken from the page's HTML on 8 December 2026, in the menu's order.

| Value | Shown as | A GPX waypoint with this name arrives as | GPeeks reads it as |
| --- | --- | --- | --- |
| `aid_station` | Aid Station | dropped | Checkpoint |
| `atm` | ATM | dropped | Other |
| `auto_lap` | Auto Lap | dropped | Other |
| `bar` | Bar | dropped | Food |
| `bike_parking` | Bike Parking | dropped | Parking |
| `bike_share` | Bike Share | dropped | Other |
| `bike_shop` | Bike Shop | dropped | Shop |
| `camping` | Camping | Camping (tent) | Camping |
| `caution` | Caution | dropped | Danger |
| `coffee` | Coffee | dropped | Food |
| `control` | Control | dropped | Checkpoint |
| `convenience_store` | Convenience Store | dropped | Shop |
| `ferry` | Ferry | dropped | Other |
| `first_aid` | First Aid | dropped | Checkpoint |
| `food` | Food | Food (knife and fork) | Food |
| `gas_station` | Gas Station | dropped | Shop |
| `generic` | Generic | Generic (dot) | Other |
| `geocache` | Geocache | Geocache (box) | Other |
| `hospital` | Hospital | dropped | Other |
| `library` | Library | dropped | Other |
| `lodging` | Lodging | Lodging (bed) | Lodging |
| `monument` | Monument | dropped | Other |
| `park` | Park | dropped | Other |
| `parking` | Parking | Parking (car) | Parking |
| `rest_stop` | Rest Stop | dropped | Food |
| `restroom` | Restroom | dropped | Toilet |
| `shopping` | Shopping | dropped | Shop |
| `shower` | Shower | dropped | Other |
| `summit` | Summit | Summit (peak with flag) | Summit |
| `swimming` | Swimming | dropped | Other |
| `trailhead` | Trailhead | dropped | Other |
| `transit_center` | Transit Center | dropped | Other |
| `viewpoint` | Viewpoint | dropped | Other |
| `water` | Water | Water (bottle) | Water |
| `winery` | Winery | dropped | Food |

- **Value** is the entry's `data-value`, the name the dashboard uses internally. **Shown as** is the text in the menu.
- **A GPX waypoint with this name arrives as:** what the dashboard shows after importing a GPX file in which a waypoint has the menu's text in `<sym>` and `<type>` (test of 8 December 2026, below). "Dropped" means the waypoint is not there at all after the import.
- **GPeeks reads it as:** the kind that `WaypointMapping` (`Sources/GPeeks/WaypointMapping.swift`) makes of this word in a file's `<sym>` or `<type>`. A Karoo export never has them, since it has no waypoints at all (see below); they can come from other programs.

## What the import keeps

The dashboard's GPX import keeps a waypoint only if its `<sym>` and `<type>` are one of nine names: Food, Water, Parking, Camping, Lodging, Geocache, Summit, Generic, Danger. A waypoint with any other name is dropped.

- 7 December 2026: first test; these nine names found. "Danger" is not in the menu, where the entry is "Caution", but the import takes it.
- 8 December 2026: a file with one waypoint for each of the 35 types, the menu's text in `<sym>` and `<type>` ("Aid Station", "Control" …). Eight arrived, each with its symbol: Camping, Food, Generic, Geocache, Lodging, Parking, Summit, Water. The other 27 were dropped, among them Caution, Control, Aid Station, Restroom and Convenience Store.
- 8 December 2026: the same with the internal values in `<sym>` and `<type>` (`aid_station`, `control` …, all lower case). None of the 35 arrived, not even `food` or `generic`: the import wants the nine names exactly as written above, with the capital letter.

## What others found

The thread "Feature request: POI import by any .gpx file" in Hammerhead's community forum (<https://support.hammerhead.io/hc/en-us/community/posts/360038374193?page=2>, read on 8 December 2026) has the same result from other users, found around July 2026. Hammerhead itself has not confirmed a list.

- Krzysztof: the dashboard imports `<wpt>` only if both `<type>` and `<sym>` are present and are one of the types, case-sensitive. His list had eight; Marcin Gryszkalis added Water, which makes the nine above.
- Marcin Gryszkalis: the value in `<sym>` need not be the same as in `<type>`; it "can be Generic". Not tried here: whether `<sym>` may be any text, and so whether only `<type>` decides.
- Routes synced from Ride with GPS bring their POIs, by a way of their own and not through GPX; one user reports the same for Strava (a water POI arrived). The dashboard's 35 types look like those of Ride with GPS.
- Karoo software 1.579.2220 gave extensions the POIs along a route.
- Tools that rewrite a GPX file for the import: <https://mendalka.github.io/gpx-poi-karoo-app/> (maps some 65 names of other planners to the nine) and the `--karoo` option of KomootGPX (<https://github.com/timschneeb/KomootGPX/pull/31>).

## From GPeeks to the Karoo

What GPeeks writes into `<sym>` and `<type>` for the Karoo (`WaypointKind.gpxName(for:)` in `Sources/GPeeks/Waypoints.swift`), and so what arrives on the device. Only names the import keeps are used. The kind itself is written beside it in `gpeeks:waypoint`, so GPeeks gets it back when it reads the file again.

| GPeeks kind | Written and shown on the Karoo as |
| --- | --- |
| Food | Food |
| Shop | Food |
| Water | Water |
| Lodging | Lodging |
| Camping | Camping |
| Summit | Summit |
| Danger | Danger |
| Parking | Parking |
| Checkpoint | Geocache |
| Toilet | Generic |
| Other | Generic |

Control would suit a checkpoint better, Restroom a toilet and Convenience Store a shop, but the import drops them. A checkpoint is written as Geocache instead: no rider looks for geocaches, so the type's symbol, a box, is free to set checkpoints apart from the dots of Generic.

## What the Karoo exports

The dashboard's GPX export has no waypoints, whatever their type. Test of 8 December 2026: a straight 10 km line of 201 track points with 35 waypoints, imported, each waypoint given another type from the menu, saved and exported again. The exported file had the name and two track points, the ends of the line: no `<wpt>`, no `<ele>`, and the points in between simplified away.

So nothing set in the dashboard comes back to GPeeks through GPX, and a file should not be passed through the Karoo and back: waypoints, heights and track points are lost.

## Open

- Whether the dashboard has another export that keeps the waypoints.
