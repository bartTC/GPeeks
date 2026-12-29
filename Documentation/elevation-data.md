---
summary: >-
  How GPeeks loads heights for a route that has none or wrong ones, and where
  terrain heights mislead.
---

# Elevation data

Load elevation data when a route has no heights, or replace heights that are
wrong. Heights make the profile, climbs, gradient colours and time estimate
possible.

Replacing heights is not an accuracy upgrade for every file: a barometric
recording can describe the road better than the terrain model. Terrain heights
can be misleading at bridges and tunnels. Loaded heights appear immediately and
are written into the GPX file on the next save; fetching them cannot be undone.

The sections below explain when to load heights and what to expect, then where
the terrain data comes from, how a height is read from it and how the heights
are smoothed. The service and its terms are in
[Terrain Tiles](external-services.md#terrain-tiles).

## When to load heights

- **A file without heights**, as a route exported from a Karoo: GPeeks offers to
  load them. Without heights there is no profile, no climbs, no colours and no
  time estimate.
- **A file whose heights are wrong**: GPeeks can replace them all. It asks
  first. Correct heights do not become more accurate by this: a recording with a
  barometer knows the road better than a terrain model does.

Loaded heights count at once: the profile, climbs, gradient colours and time
estimate use them as soon as they arrive. Until the next save, the file on disk
keeps its heights. Saving writes the loaded heights into the file in place of
its own. Fetching them is no step to undo. Waypoints on the track that have no
height get the height of the track point at their distance; waypoints off the
track get none. Replacing the heights of a file keeps the height of each
waypoint that already has one.

## What to expect

- The ascent of a track with fetched heights is that of the terrain under the
  line, smoothed. A tunnel goes over the mountain, a bridge through the valley,
  and both add ascent and descent that the road does not have.
- A track whose points lie beside the road, as a route drawn by hand, gets the
  heights of where its points are.
- Where a tile cannot be loaded, the whole fetch fails and nothing is changed: a
  file with heights keeps them, and a file without stays without. The app shows
  the error.

## Where from

The terrain tiles that Mapzen made and Amazon hosts, in Terrarium format, which
codes heights in colours, at zoom 12. At zoom 12 the world is 4096 × 4096 tiles.
A tile is a PNG of 256 × 256 pixels, each a height coded in its colours:

```text
height = red · 256 + green + blue / 256 − 32768     (metres)
```

A pixel is about 38 m wide at the equator and narrower towards the poles. In
central Europe it is about 25 m, near what the data behind the tiles has there.
Elsewhere the data is coarser or finer; the sources are listed in About GPeeks.

Only the tiles the track runs through are fetched, six at a time. The points of
the track are not sent: the server learns which tiles, each about 6 km wide at
50° N.

## The height of a point

The height of a point is read between the centres of the four pixels around it,
weighted by how near each is. At the edge of a tile the tile's last pixel
counts, not the neighbouring tile's first.

## Smoothing

Every height read as described above is then replaced by the average over 100 m
of track around its point: all points within 50 m before and after it along the
track, the point itself included. A point with no other point within 50 m keeps
its own height. Where the track starts or ends, the window covers the points on
one side only. The distance along the track does not grow across a gap between
segments, so the window reaches across the gap.

The reason: a terrain model knows the hillside, not the road cut into it. Read
point by point, a road along a slope goes up and down with every step to the
side, and that adds up to climbing that is not there.

## Code reference

The loader is `ElevationLoader` in `Sources/GPeeks/Elevation.swift`.
`GPeeks --elevation-test in.gpx out.gpx` fetches the heights for a file, in
place of any it has, writes them into a copy and prints the number of points and
how many have a height, the ascent and descent, and the lowest and highest
height.
