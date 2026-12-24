# Known issues

What GPeeks is known to get wrong or to leave out, as of 24 December 2026. An
issue is taken off this list when it is fixed.

**Check file compatibility before saving a plan through another tool.** Other
programs may discard hidden waypoints altogether. These file issues come first
below, followed by surface and display problems.

## Waypoints and the file

- **Other programs do not see hidden waypoints.** A file saved again by another
  program may no longer have them.
- **A file whose elements carry a prefix is not read.** XML allows `<gpx:trkpt>`
  in place of `<trkpt>`; GPeeks then finds no track and says that the file has
  no track or route points.

## Surface

- **The same GPX file can give different travel times on two Macs.** Even with
  **Show surface** off, GPeeks uses [surface matches](surface.md) saved on the
  Mac or works them out from previously downloaded map data. This background
  lookup requires no network connection. GPeeks updates the time estimate as
  soon as the matches are available. Where the surface is unknown, it assumes
  asphalt for cycling and firm ground for hiking and running. The GPX file does
  not include the matches.
- **The surface of a stretch can be that of a neighbouring way.** A stretch gets
  the surface of the nearest way of OpenStreetMap that runs the same direction
  within 30 m. At crossings, and where a cycle path runs beside a road, that can
  be the wrong way.
- **A way without a `surface` tag is guessed from its kind:** a road is taken as
  asphalt, a `track` as gravel, a `path` as ground.

## Elevation profile

- **Waypoint symbols can cover the numbers of the climbs.** The symbols above
  the profile keep clear of each other and of the labels of cut-offs and stops,
  but not of the climbs' numbers.

- **A gap between two segments shows as a wall.** The distance does not count
  the gap, so where the heights on its two sides differ, the profile jumps, and
  the stretch there has an impossible gradient.

## Map

- **Climb labels can cover place names, kilometre marks and the track.** They
  keep clear of each other and of the waypoint markers only.
- **A fully covered window draws neither map nor track.** While the window is
  completely behind others, or the screen is locked, MapKit draws neither the
  map nor the track; only the markers appear. Seen twice. Whether the window
  recovers by itself once it is visible again has not been checked.
