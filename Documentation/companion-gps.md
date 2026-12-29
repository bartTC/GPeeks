---
summary: >-
  How Companion matches GPS readings to the track and decides when a waypoint
  counts as reached or passed.
---

# GPS positions and waypoint detection

A GPS reading gives coordinates and an accuracy radius. Companion matches those
coordinates to a distance along the route. Two roads can be a few metres apart
on the map and several kilometres apart along the route. That distinction
determines which waypoint comes next.

[Ride progress and finish detection](companion-progress.md) applies these rules
to the situations of a ride: readings off the track, a rider who turns back, a
route that crosses itself, the finish and a loop.

## Location readings

Companion keeps one browser location watch while the page is visible and live
location is enabled for an unfinished ride. The browser determines the interval
between readings. Hiding the page stops the watch. On return a fresh reading can
place the rider several waypoints ahead. The gap supplies no evidence of when
the rider passed any of them.

| Quantity                              | Default limit | Result beyond the limit          |
| ------------------------------------- | ------------- | -------------------------------- |
| Age of the reading                    | 30 s          | Retain the last usable position. |
| Time ahead of the device clock        | 1 s           | Treat the reading as stale.      |
| Reported accuracy radius              | 50 m          | Retain the last usable position. |
| Distance to the nearest track segment | 100 m         | Report an off-track position.    |

Equality is within each limit. Coordinates must be valid and the accuracy radius
must be positive and finite. The accuracy limit, track distance limit and
waypoint radius are separate settings, labelled **GPS accuracy**, **Track
distance limit** and **Waypoint radius**. All other limits in this article are
fixed.

## Crossings and parallel roads

Companion projects a reading onto each line between consecutive points within a
track segment. It never projects across a gap between segments. On the route, it
compares local minima in the distance from the reading to the track, the places
where the track comes closer to the reading than on either side. A candidate
must lie within the track distance limit and no farther from the reading than
the best match plus the accuracy radius of the reading, capped at 25 m extra.
With a best match 8 m away and an accuracy radius of 12 m, candidates up to 20 m
away remain in the comparison.

- If the last on-track position is at most 30 seconds older than the reading,
  the preferred range runs from 50 m behind that position to 50 m ahead plus 40
  m for each second between the two. After 5 seconds this gives a range from −50
  m to +250 m.
- Above a reported speed of 1 m/s, a reported heading favours track segments
  pointing in the direction of travel. The cosine of the angle between the
  heading and the direction of the segment must exceed 0.7.
- Each preference applies only if it leaves a match. If a remaining candidate
  lies more than 50 m along the route from the best remaining match, the reading
  is ambiguous. The last usable position stands.

## Off-track positions

Beyond the track distance limit, the nearest segment gives the distance to the
track. The distance to the next waypoint is a straight line from the GPS
position. An off-track reading cannot confirm arrival, the change of a waypoint
to **Reached**, or passage.

Until the first unambiguous on-track reading, progress stays at zero. The first
visible waypoint remains the target, or the finish if there are no intermediate
waypoints. The approximate forecast counts from the start at the current time
and includes the planned stops. It excludes the journey to the track. The
[forecast](companion-timing.md) is approximate (≈) whenever the position is not
on the track.

Once the ride has started with that first on-track reading, an off-track reading
can move the estimated position within the current leg. A leg is the part of the
track between two consecutive visible waypoints, with the start and the finish
as the outer ends. An off-track reading cannot change the target. The first
on-track match and each return to the track can confirm passage of several
waypoints at once.

For example, a straight 40 km route has waypoints with planned stops at 10, 20
and 30 km. A first reading 300 m beside the 25 km mark leaves all three ahead. A
reading on the track at 25 km puts the first two behind the rider. Only the stop
at 30 km can still delay the finish.

## Approaching and leaving a waypoint

Companion takes the visible waypoints in their order along the track, followed
by the finish. A waypoint on the far side of a bend can be closer than the next
one in that order. The order decides which waypoint to test. A hidden waypoint
and a waypoint off the track are never tested, so neither is reached or passed.

Two radii govern the change from one leg to the next. At the inner radius the
waypoint counts as reached. It stays reached up to and including the outer
radius, in either direction. The diagram shows the default boundaries on a
straight road, in metres.

```text
                 -150 -100         0        +100 +150
                   │    │          │          │    │
Enter Reached           ├──────────●──────────┤
Stay Reached       ├───────────────●───────────────┤
              ← Approach again              Next leg →
```

The dot is the waypoint. Distances before it are negative, those past it
positive. **Enter Reached** spans the inner radius and **Stay Reached** the
outer radius. Beyond the outer radius, the waypoint is ahead again on the side
before it and the next leg begins on the side past it. At −120 m on the first
approach there are 120 m left. After a reading at −98 m, a return to −120 m
leaves the state at **Reached**. The same holds for a stationary receiver whose
GPS readings move between the two positions.

### The two radii

The inner radius is the **Waypoint radius**. The difference between the two
radii is the buffer, a distance. Companion calculates it in metres.

```text
buffer       = min(waypoint radius / 2, 50 m)
outer radius = waypoint radius + buffer
```

| Waypoint radius | Buffer | Outer radius |
| --------------- | ------ | ------------ |
| 50 m            | 25 m   | 75 m         |
| 100 m (default) | 50 m   | 150 m        |
| 250 m           | 50 m   | 300 m        |
| 500 m           | 50 m   | 550 m        |

Keeping the previous state between the two radii is called _hysteresis_. It
keeps small changes in the GPS position from repeatedly registering an arrival
and a departure. The 50 m limit bounds the extra distance on a large radius. The
accuracy reported by the phone determines whether a reading is usable and plays
no part in the size of the buffer.

### Matching a position to a waypoint

A waypoint has coordinates of its own and a distance along the track. On import,
Companion uses the
[selected position](file-format.md#a-selected-position-along-the-track) when
valid, which requires a position on the track within 0.1 m of the waypoint.
Otherwise it uses the nearest recorded track point, taking the first on a tie. A
waypoint more than 1,000 m from that point is off the track and has no distance
along it. This limit is fixed and independent of the track distance limit for
readings. The distance in metres from the waypoint to the assigned position is
its **offset**. A shop 60 m down a side road can therefore have the same
distance along the track as the junction.

Each usable GPS position gives two distances.

- **Direct distance** from the GPS coordinates to the waypoint coordinates.
- **Progress** along the track, the distance from the start to the matched
  position less the distance from the start to the waypoint.

Arrival requires a position on the route and both conditions below.

```text
direct distance ≤ waypoint radius
|progress|      ≤ waypoint radius + offset
```

For the shop, a radius of 100 m allows 160 m along the track on either side of
the junction. The rider still has to be within 100 m of the shop itself. On a
winding road, passing within sight of the shop a kilometre before the junction
does not count as arrival.

### Departure and passage

Companion counts a rider as having left a waypoint only when both distances
exceed the outer radius. On a hairpin, a rider 200 m past the waypoint along the
track can still be only 80 m from it in a straight line. With the defaults the
waypoint stays **Reached** as long as either distance is at most 150 m, exactly
150 m included.

Once both distances exceed the outer radius, the position along the track
decides what happens next.

- **Past the waypoint** (progress > +150 m by default), the next leg begins.
- **Back on the approach** (progress < −150 m), the same waypoint is ahead
  again. Reaching it a second time takes another reading within the inner
  radius.

The same straight road gives the following sequence of readings. The distance
left is measured along the track to the waypoint itself and is 0 m while the
waypoint is reached.

| Progress | State             | Distance left to this waypoint |
| -------- | ----------------- | ------------------------------ |
| −120 m   | Approaching       | 120 m                          |
| −98 m    | Reached           | 0 m                            |
| −120 m   | Reached           | 0 m                            |
| −150 m   | Reached           | 0 m                            |
| −160 m   | Approaching again | 160 m                          |
| −120 m   | Approaching       | 120 m                          |
| −100 m   | Reached           | 0 m                            |
| +150 m   | Reached           | 0 m                            |
| +151 m   | Passed            | —                              |

Passage is final. Riding back after +151 m in this example leaves the next
waypoint as the target. A gap in GPS readings can take the rider past several
waypoints without a reading inside any of their radii. Companion applies the
same passage rule to each in turn. Once the finish is the target, arrival ends
the ride when both the straight-line distance and the remaining track distance
are within the inner radius, equality included. The finish has no outer radius.
A finished ride stays finished whatever readings follow.

While the waypoint counts as reached, the [forecast](companion-timing.md) uses
the waypoint's distance. The matched position can move past the waypoint while
the forecast still counts from it.

## Code reference

In `Companion/src/lib/`, `track.ts` places waypoints at import. In
`position.ts`, `qualityIssue` checks readings, `project` resolves track
positions and `RidePosition.update` decides arrival and passage.
