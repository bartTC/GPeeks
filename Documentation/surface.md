# Surface

GPeeks shows the estimated surface along your route, using roads and paths from
OpenStreetMap. Surface also affects the [time estimate](time-estimate.md): rough
ground usually makes the estimated journey longer.

The track stays on your Mac. GPeeks asks before downloading missing regional map
data, showing the regions and their sizes. Once downloaded, this data can be
used again without another download.

GPeeks works out the surface of every route it opens, whether the surface is
shown or not, but then only from what is already on the Mac: the surface found
for the route before, or the map data downloaded before. It downloads nothing
for that and asks nothing over the network, not even for the list of regions,
which is taken from disk however old it is. Where that is not enough, the
surface stays unknown until it is shown (Show surface in the Display panel on
the map), and then GPeeks asks to download what is missing.

The colours of the gradient lie on those of the surface. With climbs or descents
coloured as well, a climb or descent has the colours of its gradient and the
rest of the track those of its surface: never two colours in one place.

The colours describe an estimate, not a survey of the route. Nearby parallel
roads and missing map tags can give the wrong surface. Unknown surface is
treated as asphalt in the time estimate.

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
prints the share of each kind, and how long it took.

## What a way is made of

GPeeks knows five kinds of surface and "unknown". A way's kind is read from its
tags, in this order:

**1. `surface`**, if the way has one:

| Kind             | Values of `surface`                                                                                                                 |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| Asphalt          | `asphalt`, `concrete`, `paved`, `chipseal`, `metal`, `wood`                                                                         |
| Cobbles & paving | `sett`, `cobblestone`, `unhewn_cobblestone`, `paving_stones`, `bricks`, `brick`, `concrete:plates`, `concrete:lanes`, `grass_paver` |
| Compacted        | `compacted`, `fine_gravel`                                                                                                          |
| Gravel           | `gravel`, `pebblestone`, `unpaved`, `rock`, `shells`                                                                                |
| Dirt             | `ground`, `dirt`, `earth`, `grass`, `sand`, `mud`, `woodchips`, `snow`, `ice`                                                       |
| Unknown          | any other value                                                                                                                     |

**2. `tracktype`**, else: `grade1` is asphalt, `grade2` compacted, `grade3`
gravel, `grade4` and `grade5` dirt.

**3. `highway`**, else, as a guess from the kind of road:

| Kind    | Values of `highway`                                                                                                                                    |
| ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Asphalt | `motorway`, `trunk`, `primary`, `secondary`, `tertiary` and their links, `unclassified`, `residential`, `living_street`, `service`, `cycleway`, `road` |
| Gravel  | `track`                                                                                                                                                |
| Dirt    | `path`, `bridleway`                                                                                                                                    |
| Unknown | anything else, such as `footway`                                                                                                                       |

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
  first table wins: asphalt before cobbles, compacted, gravel and dirt.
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
   second. One bar shows them all, with the megabytes of all of them. A download
   that breaks off, or is cancelled, keeps what has arrived (`.osm.pbf.part`)
   with the address of the dated file the region's address led to and its
   `ETag`. The next download asks that file for the rest, with `Range` and
   `If-Range`; if the file has changed the server sends it whole, and if it is
   gone the download starts again from the region's address.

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

## What is kept

The surfaces found for a track are kept in `~/Library/Caches/GPeeks/surface` and
are there at once the next time (see
[Data on the Mac and on the network](data-on-disk.md)). They are not worked out
again while that file is there: after map data was deleted and downloaded anew,
the surface of a track seen before is still the old one. Settings > Storage
deletes both.

## Code reference

The code is `SurfaceLoader` in `Sources/GPeeks/Surface.swift` and `OSMFile` in
`Sources/GPeeks/OSMData.swift`.
