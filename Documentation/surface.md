---
summary: >-
  How GPeeks matches a track to roads and paths in OpenStreetMap, and when those
  matches can be wrong.
---

# Surface

GPeeks shows the estimated surface along the route, using roads and paths from
OpenStreetMap. Surface also affects the [time estimate](time-estimate.md): rough
ground usually makes the estimated journey longer.

Each stretch of the track gets one **surface match**: the surface kind found for
it from the map, or read from the file. A **lookup** is the search for those
matches in the map data. The map data comes as **extracts**, one OpenStreetMap
file per region. A **way** is an OpenStreetMap road or path.

The track stays on the Mac. The extracts come from
[Geofabrik](external-services.md#geofabrik-download-server), which learns which
regions the track runs through, not the track. GPeeks asks before downloading
missing extracts, showing their regions and sizes. A downloaded extract is used
again without another download.

[Saved surface matches](file-format.md#saved-surface) take precedence over local
maps and caches, even with **Show Surface** off. A saved plan keeps the same
ground assumptions offline, including any unknown stretches. Newer local maps do
not automatically refresh these matches.

Without saved matches, a lookup checks the local cache and the extracts already
on the Mac. This check makes no network requests. If an extract it needs is
missing, the lookup waits for download approval.

Removing the surface clears the matches from the open plan. The time estimate
immediately assumes asphalt on a bike and firm ground on foot. Automatic
matching stays off for that plan until the file is opened again. **Load Surface
Data** reads the regional maps again rather than the local cache. Removing
matches leaves the extracts and the matches of other open plans intact.

Saving or sharing writes the matches the plan holds at that moment, provided at
least one stretch has a known kind. A plan whose stretches are all unknown holds
matches that are shown but writes none. While a lookup runs, the plan holds no
matches, so a save or shared copy made then has none. The lookup does not delay
a save. When it finishes, the plan can be saved again, and the next save or
shared copy includes its matches; finishing the lookup does not write the file.
If the surface has been removed, saving or sharing omits the block. A file
without the block carries no preference into the next session: opened again, it
is matched like any file without saved matches.

The surface is an estimate, not a survey of the route. Nearby parallel roads and
missing map tags can give the wrong surface. Unknown surface is treated as
asphalt on a bike and firm ground on foot.

## How wrong it can be

- The surface of a stretch can be that of a neighbouring way: at crossings, and
  where a cycle path runs beside a road
  ([Known issues](known-issues.md#surface)).
- A way without `surface` and `tracktype` is guessed from its kind. A
  residential street of cobbles is then asphalt, a paved forest track gravel.
- OpenStreetMap is as good as those who mapped the region.
- The time estimate uses the surface ([Time estimate](time-estimate.md)), with
  factors of its own for a bike and on foot: wrong here, it is wrong there.

## What a way is made of

GPeeks knows five kinds of surface and "unknown". A way's kind is read from its
tags in this order. A `surface` tag decides the kind even when its value is not
in the list below, which gives unknown. A `tracktype` tag is read only without a
`surface` tag, and a value other than `grade1` to `grade5` is ignored.

**1. `surface`**, if the way has one:

**Kind**

: **Values of `surface`**

Asphalt

: `asphalt`, `concrete`, `paved`, `chipseal`, `metal`, `wood`

Cobbles & paving

: `sett`, `cobblestone`, `unhewn_cobblestone`, `paving_stones`, `bricks`,
`brick`, `concrete:plates`, `concrete:lanes`, `grass_paver`

Compacted

: `compacted`, `fine_gravel`

Gravel

: `gravel`, `pebblestone`, `unpaved`, `rock`, `shells`

Dirt

: `ground`, `dirt`, `earth`, `grass`, `sand`, `mud`, `woodchips`, `snow`, `ice`

Unknown

: any other value

**2. `tracktype`**, else: `grade1` is asphalt, `grade2` compacted, `grade3`
gravel, `grade4` and `grade5` dirt.

**3. `highway`**, else, as a guess from the kind of road:

**Kind**

: **Values of `highway`**

Asphalt

: `motorway`, `trunk`, `primary`, `secondary`, `tertiary` and their links,
`unclassified`, `residential`, `living_street`, `service`, `cycleway`, `road`

Gravel

: `track`

Dirt

: `path`, `bridleway`

Unknown

: anything else, such as `footway`

## Matching the track to the ways

This section describes a lookup. Saved matches are not matched again: each
stretch takes the kind of the saved span that contains its midpoint.

Each stretch of the track (about 100 m, see
[Stretches](distance-and-climbs.md#stretches)) is looked at in three sample
points, at one sixth, one half and five sixths of its length. At each sample
point the direction of travel is taken from the track 15 m before and 15 m after
it. Where the track ends within those 15 m, the direction is taken up to the
start or the finish.

Among the pieces of ways within 30 m of a sample point, the one with the lowest
cost is taken. A piece is the part of a way between two of its nodes, a node
being a point on the way. The cost is:

```text
cost = distance to the piece (m) + 25 · across + penalty
```

- **distance** is the shortest distance from the sample point to the piece.
- **across** is the sine of the angle between the piece and the direction of
  travel: 0 for a piece that runs along the track, 1 for one at a right angle.
  At a right angle the piece counts as 25 m further away, at 30 degrees as 12.5
  m.
- **penalty** is 8 m for a `footway` or `pedestrian` way, since pavements run
  beside the road.

With no piece within 30 m, the sample point is unknown. Otherwise its kind is
the kind of the piece with the lowest cost.

Then, for each stretch:

- **Votes.** A stretch takes the kind that most of its three sample points give.
  A sample point that gives unknown does not vote, unless all three do; then the
  stretch is unknown. On a tie, the kind earlier in this list wins: asphalt,
  cobbles & paving, compacted, gravel, dirt.
- **Single stretches.** From the second to the second-last stretch, a stretch
  that differs from the stretch before and the stretch after, where those two
  agree, takes their kind. It is most likely a crossing or a path alongside. The
  stretches are checked in route order, so a changed stretch counts with its new
  kind for the next one. Unknown counts as a kind here, so a stretch between two
  unknown stretches becomes unknown. The first and last stretch never change,
  and the rule does not apply to tracks of two stretches or fewer.

## The map data

1. **Which regions.** Every 30th sample point, about one per kilometre, is
   looked up in Geofabrik's list of extracts. For each of these kilometre points
   the region is the smallest one whose outline holds it, by the area of its
   bounding box. The list is fetched once and kept for 30 days.

2. **Downloading.** An extract that is not on the Mac yet is downloaded only
   once the user has agreed; GPeeks says which regions and how large they are.
   An extract on disk is used as it is, however old. Up to three regions are
   downloaded at once, because Geofabrik gives each connection only a few
   megabytes a second. A download that breaks off, or is cancelled, keeps what
   has arrived in a partial file (`.osm.pbf.part`). The partial file records the
   dated file that the region's address led to, and that file's validator: its
   `ETag`, or else its `Last-Modified` date. The next download asks the server
   for the rest of that file (`Range`, `If-Range`). The server sends only the
   rest if the file is unchanged, and the whole file otherwise. If the dated
   file is gone, the download starts again from the region's address.

3. **Reading.** An extract is a PBF file, a compressed binary form of
   OpenStreetMap data. GPeeks reads all of its parts in two rounds: first the
   nodes that lie in a corridor around the track, then the ways that run through
   those nodes. The corridor is made of grid cells 0.005° high, about 550 m from
   north to south, and 0.005° wide, which is narrower towards the poles (about
   390 m at 45°). Around each sample point it reaches two cells to every side.

   If a part of an extract cannot be read, the lookup stops with a message and
   keeps no matches. Leaving roads out without a message would match the track
   to whatever lies next to them.

   The PBF reader bounds length-delimited fields to the remaining bytes and
   rejects truncated blob headers. Headers must be below 64 KiB; compressed and
   uncompressed blobs are limited to 32 MiB before memory is allocated. Invalid
   blob headers or decompression failures report a read error.

A way counts if it has a `highway` tag, its `area` tag is not `yes`, and its
`highway` value is none of these: `proposed`, `construction`, `platform`,
`steps`, `corridor`, `elevator`, `bus_stop`, `rest_area`, `services`, `raceway`.

## Surface data in an open plan

<!--
Each first-column label under "Situation" names exactly one Scenario in
Tests/GPeeksTests/SavedSurfaceTests.swift. Add, rename or remove both together.
The test compares the labels and checks for duplicates. Assert the results
independently in Swift. Run just mac test --filter SavedSurfaceTests from the
repository root and just gpx parity for the exported hiking plan.
-->

A plan can hold surface matches in memory before they are saved. The estimate
uses the current matches. For example, on a flat 600 m hike at 4.5 km/h with no
fatigue or breaks, firm ground takes 480 seconds, so 100 m takes 80 seconds. On
foot the factors for gravel and dirt are 0.95 and 0.90
([Surface factors on foot](time-estimate.md#surface-factors-on-foot-and-their-assumptions)).
If the route includes 100 m of gravel and 100 m of dirt, those stretches take 80
/ 0.95 and 80 / 0.90 seconds, about 84 and 89 seconds. With 320 seconds on the
other 400 m, the total is about 493 seconds. Removing the matches returns the
estimate to 480 seconds.

### Opening and editing

| Situation                                | Surface in the plan                                                                                 | Effect                                                                                                         |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Saved matches with the overlay on or off | Saved kinds are used and no lookup runs, with Show Surface on or off.                               | The time estimate is the same with Show Surface on and off.                                                    |
| All stretches unknown                    | The lookup finishes with every stretch unknown, and the plan holds those matches.                   | Nothing is written to the file or to a shared copy, and the surface can still be removed.                      |
| Removal in a protected file              | A read-only file keeps its matches, and removal is not offered.                                     | In a writable file, removal deletes the GPeeks surface data and leaves other programs' extensions in the file. |
| Removal with two plans open              | Only the edited plan loses its matches. The other plan keeps its matches and Show Surface.          | Undo and redo work after saving. Saving and sharing use the current matches of each plan.                      |
| Reversal after removal                   | Undoing the removal after the track was reversed restores the kinds in reversed order.              | After the removal is saved and the file is opened again, a local lookup runs again.                            |
| Local matches and a reversed track       | Reversing the track reverses the matches. Changing heights keeps them.                              | Saved and shared copies follow the track order, and the file keeps one surface block.                          |
| Sharing during a local lookup            | While the lookup runs, the plan holds no matches, so the estimate and a copy shared then have none. | A copy shared after the lookup finishes includes the matches.                                                  |

### Map lookups

| Situation                            | Surface in the plan                                                              | Effect                                                                               |
| ------------------------------------ | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Missing regions after removal        | While the download awaits approval, the plan holds no matches.                   | Undo restores the earlier matches and drops the pending request, without a download. |
| Region lookup fails before approval  | The plan holds no matches. Retrying checks which regions are missing.            | Downloading those regions still needs approval.                                      |
| New lookup with local maps           | The regional maps are read again, even when the local cache holds matches.       | The new matches replace the cache, and a save writes them.                           |
| New lookup with an approved download | The plan holds no matches until the download finishes, then holds the new ones.  | A save while waiting writes no matches. The next save writes the new ones.           |
| Cancelled download after removal     | The plan stays without matches, and Show Surface is off.                         | A later save writes no matches. Only Load Surface Data starts a lookup again.        |
| File change during a lookup          | Opening another file discards the result of the lookup for the earlier file.     | The plan keeps the matches saved in the other file.                                  |
| New heights during a regional lookup | Changing heights does not cancel the lookup, which still needs the same regions. | The lookup can finish and request approval.                                          |
| New heights during a local lookup    | The local result still applies to the route.                                     | The estimate uses the new heights together with the matched ground.                  |
| Undo during a new lookup             | Undo restores the original matches.                                              | A result that arrives after the undo does not replace them.                          |

### Saving and reloading

| Situation                           | Surface in the plan                                                                     | Effect                                                        |
| ----------------------------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| Undo while saving a removal         | Undo restores the matches in the plan, even while the save runs.                        | The next save writes them back to the file.                   |
| Removal during a save               | A removal made while a save runs is not part of that save.                              | The next save writes the plan without matches.                |
| Reload after an unsaved removal     | Reloading takes the matches from the file, even when only notes changed outside GPeeks. | The next save keeps the restored matches.                     |
| Declined reload after removal       | The removal stays in the plan and unsaved.                                              | Undo restores the original kinds.                             |
| Changed matches in an external file | Reloading takes the changed kinds from the file.                                        | The estimate reflects the new ground.                         |
| Changed track coordinates           | Matches saved for other coordinates are not used, even when the length is the same.     | The file supplies no surface data.                            |
| Reversed loop                       | The two directions of a closed track have different cache keys.                         | Local results for one direction are not reused for the other. |

### Ground set over the matches

An assistant connected to GPeeks can set the kind of ground on a part of the
route with [`set_surface`](mcp-server.md#changing), for ground an organiser or a
road book describes better than OpenStreetMap. The plan then holds these kinds
like matched ones: the estimate uses them and a save writes them. Nothing in the
plan or the file marks them as set.

- The part is applied to whole stretches. A stretch takes the kind when its
  midpoint lies in the part, from the start of the part up to but not including
  its end. A part too short to contain a midpoint sets the one stretch that
  contains the middle of the part. With stretches of 100 m, a part from 2.03 km
  to 2.97 km sets the ten stretches from 2.0 km to 3.0 km, a part from 2.06 km
  to 2.94 km sets the eight from 2.1 km to 2.9 km, and a part from 1.01 km to
  1.02 km sets the stretch from 1.0 km to 1.1 km.
- Stretches outside the parts keep their kind. Without matches they become
  `unknown`, and the estimate treats them as it treats unknown ground.
- Setting a part is one step of Undo. When every stretch is `unknown`
  afterwards, the plan holds no matches, as after a removal.
- A new lookup replaces the kinds that were set. It runs only after the matches
  were removed, so kinds saved in the file stay through opening and saving.

## What is kept

The GPX file keeps the surface kinds and their distances, as `kind` values
`asphalt`, `compacted`, `gravel`, `cobbles`, `dirt` and `unknown`
([Saved surface](file-format.md#saved-surface)). Regional extracts and the local
surface cache in `~/Library/Caches/GPeeks/surface` stay on the Mac. Clearing
[local map data](data-on-disk.md#what-is-kept-and-where) removes the extracts
and cached matches. It leaves the GPX file unchanged.

## Surface shares from the command line

`GPeeks --surface file.gpx` prints the share of each kind along the file, in per
cent of its stretches. It uses the saved matches when the file has them.
Otherwise it finds the extracts for the route and downloads the missing ones
without asking, then matches the route as the app does. Running the command is
the request, so it does not ask as the app does. It prints each missing region
and the size of its download first.

## Code reference

The code is `SurfaceLoader` in `Sources/GPeeks/Surface.swift`, `OSMFile` in
`Sources/GPeeks/OSMData.swift` and the reading of saved matches in
`Sources/GPeeks/GPXSurface.swift`.
