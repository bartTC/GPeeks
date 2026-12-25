# Known issues

What GPeeks is known to get wrong or to leave out, as of 25 December 2026. An
issue is taken off this list when it is fixed.

**Check file compatibility before saving a plan through another tool.** Other
programs may discard hidden waypoints altogether. These file issues come first
below, followed by limitations of the time estimate, surface data and display.

## Waypoints and the file

- **Other programs do not see hidden waypoints.** A file saved again by another
  program may no longer have them.
- **A file whose elements carry a prefix is not read.** XML allows `<gpx:trkpt>`
  in place of `<trkpt>`; GPeeks then finds no track and says that the file has
  no track or route points.

## Time estimate

**Fatigue carries over after an overnight stop.** If the athlete recovers during
sleep, GPeeks can overestimate the time needed for later stages. The
[time estimate](time-estimate.md) calculates fatigue from moving time since the
start of the route. Breaks and planned stops add to elapsed time but leave
fatigue unchanged.

Consider two plans for the same climb after 15 hours of riding. The rider starts
at 200 W and loses 1% of the starting power per riding hour, or 2 W. In the
first plan the rider climbs straight away at 170 W. In the second, the rider
sleeps for 8 hours at the foot of the climb. GPeeks still assumes 170 W, so the
climb takes just as long and arrival at the summit is exactly 8 hours later. A
rider who regains some power overnight could climb faster.

The duration of a stop alone gives no reliable measure of recovery. The same 8
hours could include a full night's sleep or a long wait for repairs. Accounting
for recovery would require a separate assumption about how much fatigue the
athlete expects to lose at that waypoint. The plan records only the duration of
the stop.

## Surface

- **A file without saved surface matches can give different travel times on two
  Macs.** Even with **Show Surface** off, GPeeks checks the local cache and
  downloaded maps. A [saved surface](surface.md) takes precedence. It can be out
  of date if the ground has changed since the match.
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
