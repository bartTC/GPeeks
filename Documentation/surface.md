# Surface

GPeeks shows the estimated surface along the route, using roads and paths from
OpenStreetMap. Surface also affects the [time estimate](time-estimate.md): rough
ground usually makes the estimated journey longer.

The track stays on the Mac. GPeeks asks before downloading missing regional map
data, showing the regions and their sizes. Once downloaded, this data can be
used again without another download.

[Saved surface matches](file-format.md#saved-surface) take precedence over local
maps and caches, even with **Show Surface** off. A saved plan keeps the same
ground assumptions offline, including any unknown stretches. Newer local maps do
not automatically refresh these matches.

Without usable matches, GPeeks checks the local cache and previously downloaded
maps. This lookup makes no network requests. A lookup that needs missing
regional maps waits for download approval.

Removing the surface clears the matches from the open plan. The time estimate
immediately assumes asphalt on a bike and firm ground on foot. Automatic
matching stays off for that route until the next open. An explicit request for
surface data during that session bypasses the old match cache and reads the
regional maps again. Removing matches leaves those maps and the matches in other
open plans intact.

Saving or sharing includes the matches available at that moment if at least one
stretch has a known class. An unfinished lookup does not delay a save. Finishing
the lookup enables a new save without changing the file on disk. The next save
or shared copy includes the result. If the surface has been removed, saving or
sharing omits the block. The absence of that block carries no preference into
the next session.

The surface is an estimate, not a survey of the route. Nearby parallel roads and
missing map tags can give the wrong surface. Unknown surface is treated as
asphalt on a bike and firm ground on foot.

The sections below explain the surface classes and matching rule, followed by
download, processing and storage details.

## How wrong it can be

- The surface of a stretch can be that of a neighbouring way: at crossings, and
  where a cycle path runs beside a road ([Known issues](known-issues.md)).
- A way without `surface` and `tracktype` is guessed from its kind. A
  residential street of cobbles is then asphalt, a paved forest track gravel.
- OpenStreetMap is as good as those who mapped the region.
- The time estimate uses the surface ([Time estimate](time-estimate.md)), with
  factors of its own for a bike and on foot: wrong here, it is wrong there.

`GPeeks --surface file.gpx` reads the surface of a file without a window and
prints the share of each kind. It reads saved matches first.

## What a way is made of

GPeeks knows five kinds of surface and "unknown". A way's kind is read from its
tags, in this order:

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

Each stretch of the track (about 100 m, see
[Distance, ascent and climbs](distance-and-climbs.md)) is looked at in three
places, evenly spread along it. At each place GPeeks knows the direction of
travel, from the track 15 m before and after.

Among the pieces of ways within 30 m of the place, the one with the lowest cost
is taken:

```text
cost = distance to the way (m) + 25 · across + penalty
```

- **across** is 0 for a way that runs along the track and 1 for one that crosses
  it at a right angle. A way that crosses is as good as one 25 m further off.
- **penalty** is 8 m for a `footway` or `pedestrian` way: pavements run beside
  the road.

No way within 30 m: unknown.

Then:

- **A stretch takes what most of its three places say.** Places that say
  "unknown" do not vote unless all three do. On a tie the kind higher in the
  first list above wins: asphalt before cobbles, compacted, gravel and dirt.
- **A single stretch that differs** from the same surface before and after it
  takes that surface: it is most likely a crossing or a path alongside. This
  goes from the start to the finish, and a stretch that has taken the surface of
  its neighbours counts with that surface for the next.

## The map data

1. **Which regions.** One place per kilometre of the track is looked up in
   Geofabrik's list of extracts. For each place the smallest region that
   contains it is taken (by the area of its bounding box, among those whose
   outline holds the place). The list is fetched once and kept for 30 days.

2. **Downloading.** An extract that is not on the Mac yet is downloaded only
   once the user has agreed; GPeeks says which regions and how large they are.
   An extract on disk is used as it is, however old. Up to three regions are
   downloaded at once: Geofabrik gives each connection only a few megabytes a
   second. A download that breaks off, or is cancelled, keeps what has arrived
   (`.osm.pbf.part`) with the address of the dated file the region's address led
   to and its `ETag`. The next download asks that file for the rest, with
   `Range` and `If-Range`; if the file has changed the server sends it whole,
   and if it is gone the download starts again from the region's address.

3. **Reading.** The file is in PBF format. GPeeks reads it in two rounds, each
   over all parts of the file at once: first the nodes that lie in a corridor
   around the track, then the ways that run through those nodes. The corridor is
   made of cells of 0.005° (about 550 m from north to south), two cells to every
   side of each place on the track.

   If a part of the file cannot be unpacked, reading fails with a message.
   Leaving roads out without a word would match the track to whatever lies next
   to them.

   The PBF reader bounds length-delimited fields to the remaining bytes and
   rejects truncated blob headers. Headers must be below 64 KiB; compressed and
   uncompressed blobs are limited to 32 MiB before memory is allocated. Invalid
   blob headers or decompression failures report a read error.

A way counts if it has a `highway` tag, is no area (`area=yes`), and is not one
of these: `proposed`, `construction`, `platform`, `steps`, `corridor`,
`elevator`, `bus_stop`, `rest_area`, `services`, `raceway`.

## Surface data in an open plan

<!--
Each first-column label under "Situation" names exactly one Scenario in
Tests/GPeeksTests/SavedSurfaceTests.swift. Add, rename or remove both together.
The test compares the labels and checks for duplicates. Assert the results
independently in Swift. Run just test --filter SavedSurfaceTests from the
repository root and just companion-test parity for the exported hiking plan.
-->

A plan can have surface matches in memory before they are saved. The estimate
uses the current matches. For example, on a flat 600 m hike at 4.5 km/h with no
fatigue or breaks, firm ground takes 480 seconds. If the route includes 100 m of
gravel and 100 m of dirt, those stretches take 80 / 0.95 and 80 / 0.90 seconds.
With 320 seconds on the other 400 m, the total is about 493 seconds. Removing
the matches returns the estimate to 480 seconds.

### Opening and editing

| Situation                                | Surface in the plan                                                            | Effect                                                                         |
| ---------------------------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------ |
| Saved matches with the overlay on or off | Saved classes take precedence over the local maps.                             | The time estimate is the same in both cases.                                   |
| All stretches unknown                    | The lookup is complete, with 100% unknown ground.                              | There are no matches to save or share.                                         |
| Removal in a protected file              | A read-only plan keeps its matches.                                            | In a writable plan removal leaves other programs’ extensions intact.           |
| Removal with two plans open              | Only the edited plan loses its matches. Undo and redo still work after saving. | Saving and sharing use the current matches of each plan.                       |
| Reversal after removal                   | Undo restores the classes in reverse order.                                    | After saving the removal and reopening the file, local matching can run again. |
| Local matches and a reversed track       | Changing direction reverses the matches. Changing heights preserves them.      | Shared and saved copies follow the track order.                                |
| Sharing during a local lookup            | The estimate uses the matches available at the time.                           | The first copy omits the pending result. A later copy includes it.             |

### Map lookups

| Situation                            | Surface in the plan                                                        | Effect                                                                           |
| ------------------------------------ | -------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| Missing regions after removal        | The plan has no matches while approval is pending.                         | Undo restores the old matches without a download.                                |
| Region lookup fails before approval  | Retrying checks which regions are missing.                                 | Downloading those regions still requires approval.                               |
| New lookup with local maps           | The regional maps supply fresh matches even if the cache holds older ones. | The new results replace the cache and appear in the saved plan.                  |
| New lookup with an approved download | The new matches replace the old ones.                                      | A save while waiting omits the old results. The next save includes the new ones. |
| Cancelled download after removal     | The plan stays without matches.                                            | A new lookup needs an explicit request.                                          |
| File change during a lookup          | The old result is discarded.                                               | The new plan keeps its own matches.                                              |
| New heights during a regional lookup | The route still needs the same regions.                                    | The lookup can finish and request approval.                                      |
| New heights during a local lookup    | The local result still applies to the route.                               | The estimate can use the new heights and the matched ground together.            |
| Undo during a new lookup             | The original matches return.                                               | A late response cannot replace them.                                             |

### Saving and reloading

| Situation                           | Surface in the plan                                                  | Effect                                                                |
| ----------------------------------- | -------------------------------------------------------------------- | --------------------------------------------------------------------- |
| Undo while saving a removal         | Undo restores the matches in the plan.                               | The following save restores them in the file.                         |
| Removal during a save               | The removal remains pending after the earlier save.                  | The following save omits the matches.                                 |
| Reload after an unsaved removal     | The file restores its matches even if only notes changed externally. | The next save preserves the restored matches.                         |
| Declined reload after removal       | The removal stays unsaved.                                           | Undo restores the original classes.                                   |
| Changed matches in an external file | Reload takes the new classes from the file.                          | The estimate reflects the new ground.                                 |
| Changed track coordinates           | Matches for the old geometry are invalid.                            | A file with stale matches supplies no surface data.                   |
| Reversed loop                       | The two directions have different cache keys.                        | Local results for the original direction cannot be reused in reverse. |

## What is kept

The GPX file keeps the surface classes and distances. Regional extracts and the
local surface cache in `~/Library/Caches/GPeeks/surface` stay on the Mac.
Clearing [local map data](data-on-disk.md) removes the extracts and cached
matches. It leaves the GPX file unchanged.

## Code reference

The code is `SurfaceLoader` in `Sources/GPeeks/Surface.swift` and `OSMFile` in
`Sources/GPeeks/OSMData.swift`.
