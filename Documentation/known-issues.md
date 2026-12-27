# Known issues

<!--
Each level-two heading starts one topic. Put Mac, Companion or Mac & Companion
in bold on the next line. For a limitation tied to a decision, copy its marker
and product from decisions.md and link both sections. Explain the effect on
each app here and the rationale there. Keep existing anchors for bookmarks.
Website/tests/build/decisions.test.ts checks the pairing and links.
Run just website test fast decisions.test.ts.
-->

Known bugs and limitations are grouped by topic. Each section explains when a
problem occurs and how it affects GPeeks for Mac, Companion or both.

## Time estimate

**Mac & Companion**

<!-- decision: overnight-recovery -->

**Fatigue carries over into the next stage.** Only moving time adds to
[fatigue](time-estimate.md). A break or a planned stop adds to elapsed time
without reducing fatigue. This affects power on the bike and both flat speed and
maximum ascent per hour on foot.

### Overnight stops

A rider starts at 200 W and loses 1% of the starting power per riding hour, or 2
W. After 15 hours of riding the model assumes 170 W. If the rider sleeps for 8
hours at the foot of a climb, the plan still assumes 170 W on departure. The
climb takes just as long as it would without the stop, so the planned arrival at
the summit moves back exactly 8 hours.

At departure, Companion's [live forecast](companion-timing.md) has no waiting
time left to count. If the rider can now sustain 180 W, the forecast can
overestimate the remaining riding time and understate the margin before a
cut-off. Neither the duration of a stop nor GPS positions reveal how much power
the rider regained. Accounting for
[overnight recovery](decisions.md#stop-duration-cannot-predict-recovery) would
require a separate estimate of recovery at that waypoint.

## Repeated roads

**Mac & Companion**

<!-- decision: waypoint-pass -->

**A stop without a valid selected distance can fall on the wrong visit.** A
route passes the same station at km 1 and km 5. Both recorded points have the
station's coordinates. If the file lacks a
[selected position](file-format.md#a-selected-position-along-the-track) or the
position no longer matches the track, GPeeks
[assigns the waypoint to the first pass](decisions.md#a-waypoint-belongs-to-one-pass).
A 20-minute stop intended for km 5 then delays the planned arrival at km 3 by 20
minutes. The total stop time at the finish is still correct.

In Companion, once the rider has passed the station at km 1, even a
[live match at km 5](companion-progress.md#a-waypoint-at-a-figure-eight-crossing)
cannot bring the stop back.

## Waypoints and the file

**Mac & Companion**

<!-- decision: hidden-waypoints -->

**A hidden waypoint can disappear after a save in another program.** By default,
the Mac
[keeps hidden waypoints in the metadata](decisions.md#keeping-hidden-waypoints-off-gps-displays)
so GPS devices can omit them. An editor that discards this extension removes the
point, its notes and any planned stop there. The
[alternative GPX representation](file-format.md#a-hidden-waypoint) keeps the
point as a `<wpt>`, which other devices may display.

A hidden waypoint does not split a leg in Companion, but its stop still counts.
If a 30-minute stop disappears from the file before import, all later planned
arrivals move 30 minutes earlier even though the track looks the same.

## Surface

**Mac & Companion**

<!-- decision: saved-surface -->

**A saved match can be wrong or out of date.**
[Saving the matches with the plan](decisions.md#surface-matches-travel-with-the-plan)
keeps the ground assumptions consistent across devices. A wrong match affects
both estimates. Newer maps cannot correct it until the route is matched again.
GPeeks 1.0 ignores saved matches.

- **A stretch can take the surface of a neighbouring way.** The
  [matching rule](surface.md#matching-the-track-to-the-ways) considers ways
  within 30 m. A cycle path and the road beside it can run in the same direction
  and have different surfaces.
- **Missing tags can hide rough ground.** Without `surface` or `tracktype`,
  GPeeks falls back to the kind of way. A residential street paved with cobbles
  then counts as asphalt.

### Differences from the Mac

Without usable saved matches, each Mac checks its own cache and downloaded maps,
even with **Show Surface** off. One Mac may identify a gravel road where another
assumes asphalt. Companion can use only the
[surface saved in the GPX](companion-speed.md#saved-surface). If the Mac finds
gravel after the last save, Companion may still assume asphalt for cycling or
firm ground on foot and predict an earlier arrival.

## Missing moving speed

**Companion**

<!-- decision: moving-average -->

**Track timestamps alone cannot supply an estimate.** If the file lacks the
inputs for the [speed model](companion-speed.md), Companion can show distance
but needs a
[manual moving average](decisions.md#moving-speed-needs-a-plan-or-a-manual-average)
to calculate times. For example, 40 km in 2 hours with a 24-minute stop means 20
km/h overall and 25 km/h while riding. Using 20 km/h and adding the stop again
would predict 2 hours 24 minutes.

## Backtracking

**Companion**

<!-- decision: confirmed-passages -->

**The forecast can omit the return to a passed waypoint.**
[Confirmed passages are final](decisions.md#confirmed-waypoint-passages-are-final).
If a rider turns back and travels 2 km into the previous leg, the forecast
starts at the passed waypoint. It omits the 2 km needed to return there. Once
the rider reaches the waypoint again, the remaining distance is correct and the
[earlier break](companion-progress.md#progress-along-the-route) stays out of the
forecast.

## Gaps and ambiguous positions

**Companion**

- **Background operation.** Location readings stop while the page is hidden. The
  next fix can establish progress past a waypoint without establishing its
  arrival time or the duration of a stop.
- **Repeated roads.** On an out-and-back route, the same coordinates can still
  match several legs after a long gap. The
  [live matching rule](companion-gps.md) uses the recent position when
  available.
- **Shared start and finish.** On a
  [loop](companion-progress.md#loops-without-intermediate-waypoints), a reading
  near the start can match the final approach and end the ride early. After a
  gap, a genuine return to the same point can remain ambiguous.
- **Unknown departure.** A first reading during a planned stop may leave the
  remaining wait unknown. A [forecast](companion-timing.md) marked ≈ can
  therefore be early by the time still spent at that stop.

## Device and browser limits

**Companion**

- **Android.** Companion has no integration with an Android alarm app. Its only
  alarm request uses the Apple Shortcuts URL scheme.
- **iPhone.** An [alarm request](companion-alarms.md) can express only the next
  occurrence of a local hour and minute. Companion cannot verify that Clock
  created or enabled the alarm.
- **Offline maps.** The stored GPX supplies the route and waypoints. The
  background map requires a network connection.
- **Retention.** The [local database](companion-data.md) holds a single ride.
  Clearing site data removes both progress and the local copy of the GPX.

## GPX import

**Mac**

**GPX elements with a namespace prefix can prevent import.** XML allows
`<gpx:trkpt>` in place of `<trkpt>`. GPeeks misses these points and can report
that the file has no track or route points.

## Names shortened in another program

**Mac & Companion**

A name shortened in another program to its own beginning is taken for one that
was cut, and the [original name](file-format.md#original-names) returns. For
example, a waypoint saved as Harbour Market and renamed elsewhere to Harbour
opens as Harbour Market again. Renamed to Market, it stays Market. The same goes
for the title of the route.

A version of GPeeks that writes the original names keeps a name shortened there.
GPeeks 1.1 leaves the stored title as it was, so a title shortened in 1.1 to its
own beginning returns as well.

## Elevation profile

**Mac**

- **Waypoint symbols can cover the numbers of the climbs.** The symbols above
  the profile keep clear of each other and of the labels of cut-offs and stops,
  but not of the climbs' numbers.

- **A gap between two segments can look like a wall.** The gap adds zero
  distance. If one segment ends at 500 m elevation and the next starts at 600 m,
  the profile jumps 100 m at the same distance. The gradient of the stretch
  across the gap can be unrealistically steep.

## Map

**Mac**

- **Climb labels can cover place names, kilometre marks and the track.** They
  keep clear of each other and of the waypoint markers only.
- **A fully covered window draws neither map nor track.** While the window is
  completely behind others, or the screen is locked, MapKit draws neither the
  map nor the track; only the markers appear. Seen twice. Whether the window
  recovers by itself once it is visible again has not been checked.
