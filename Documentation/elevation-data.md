# Elevation data

Load elevation data when a route has no heights, or replace heights that are
wrong. Heights make the profile, climbs, gradient colours and time estimate
possible.

Replacing heights is not an accuracy upgrade for every file: a barometric
recording can describe the road better than the terrain model. Terrain heights
can be misleading at bridges and tunnels. Loaded heights appear immediately and
are written into the GPX file on the next save; fetching them cannot be undone.

The sections below explain when to load heights and what to expect, then how the
terrain data is read and smoothed. The service and its terms are in
[External services](external-services.md).

## When

- **A file without heights**, as a route exported from a Karoo: GPeeks offers to
  load them. Without heights there is no profile, no climbs, no colours and no
  time estimate.
- **A file whose heights are wrong**: Edit > Replace Elevation Data… replaces
  them all. GPeeks asks first. Correct heights do not become more accurate by
  this: a recording with a barometer knows the road better than a terrain model
  does.

The heights are in the window at once and in the file with the next save.
Fetching them is no step to undo. Waypoints on the track that had no height get
that of their place.

## What to expect

- The ascent of a track with fetched heights is that of the terrain under the
  line, smoothed. A tunnel goes over the mountain, a bridge through the valley.
- A track whose points lie beside the road, as a route drawn by hand, gets the
  heights of where its points are.
- Where a tile cannot be loaded, nothing is changed: a file with heights keeps
  them, and a file without stays without.
- `GPeeks --elevation-test in.gpx out.gpx` fetches the heights for a file and
  prints points, ascent and descent of the result.

## Smoothing

Then every height is replaced by the average over 100 m of track around its
point: all points within 50 m before and after it along the track.

The reason: a terrain model knows the hillside, not the road cut into it. Read
point by point, a road along a slope goes up and down with every step to the
side, and that adds up to climbing that is not there.

## Where from

The terrain tiles that Mapzen made and Amazon hosts, in Terrarium format, at
zoom 12. A tile is a PNG of 256 × 256 pixels, each a height coded in its
colours:

```text
height = red · 256 + green + blue / 256 − 32768     (metres)
```

A pixel is about 25 m wide in central Europe, near what the data behind the
tiles has there. Elsewhere the data is coarser or finer; the sources are listed
in About GPeeks.

Only the tiles the track runs through are fetched, six at a time. The points of
the track are not sent: the server learns which tiles, each about 6 km wide at
50° N.

## The height of a point

The height of a point is read between the centres of the four pixels around it,
weighted by how near each is. At the edge of a tile the tile's last pixel
counts, not the neighbouring tile's first.

## Code reference

The loader is `ElevationLoader` in `Sources/GPeeks/Elevation.swift`.
