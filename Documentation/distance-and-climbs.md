---
summary: >-
  How GPeeks measures distance and ascent along a route, and how it finds and
  categorises climbs.
---

# Distance, ascent and climbs

Distance is measured along the route on the map; ascent and descent count height
changes of at least 3 m to reduce recording noise. These rules can give
different totals from another app.

A climb is at least 500 m long, gains at least 100 m and averages at least 3 %
for cycling or 5 % on foot. The settings can change the minimum ascent and
gradient; the 500 m are fixed. The steepest gradient shown for a climb is its
steepest 200 m, rather than a single point.

The sections below explain the displayed values and waypoint distances first.
The exact subdivision and climb search follow as a reference.

## Distance

The distance of a point is the sum of the great-circle distances between the
points before it (haversine, with an Earth of 6371 km radius). Heights do not
count: a kilometre is a kilometre on the map.

A file can have several segments (`<trkseg>`, or several `<trk>` or `<rte>`; a
`<rte>` beside a `<trk>` is the plan of the track and left out). A file with
only `<rte>` elements has its route points read as the track. The segments are
one route, one after the other. The gap between the end of one and the start of
the next adds no distance. On the Mac, the elevation profile shows it as a step
where the heights on its two sides differ (see
[Known issues](known-issues.md#elevation-profile)).

A point whose `lat` and `lon` are no place on Earth is left out. A height below
−500 m or above 9000 m is no height: the point is kept without one.

## Ascent and descent

The heights of the points are added up as they are in the file, with one rule: a
change counts only once it has reached 3 m from the last height that counted
(`GPXLoader.climb`). So the noise of a recording on flat ground does not add up
to hundreds of metres.

The same sum is taken for a part of the track: the chosen section, a stage.

## Climbs

Climbs and descents use the minimum ascent and gradient set for the route’s
sport: cycling has one pair, and hiking and running share another. Small dips
can remain within a climb, while a long, nearly flat approach is cut off.

The **steepest gradient** of a climb is that of its steepest 200 m: two
stretches, about 200 m in all. A stretch is longer than 100 m on a track of more
than 2000 km (see [Stretches](#stretches)).

**Descents** are found by the same search on the profile turned upside down,
with the same two minimums. Their gain and their gradients are negative.

Climbs and descents are numbered from 1, each in route order.

### Category

The category is worked out the common way, from the length in metres times the
average gradient in per cent. Only climbs with an average of 3 % or more have
one; that 3 % is fixed and does not follow the minimum gradient setting. It is a
thing of road racing: on a route on foot no climb has a category.

| Length × gradient | Category |
| ----------------- | -------- |
| 80 000 and more   | HC       |
| 64 000            | 1        |
| 32 000            | 2        |
| 16 000            | 3        |
| 8 000             | 4        |
| less              | none     |

A climb of 8 km at 8 % has 64 000 and is of the first category.

### The same climb twice

On a track that passes the same road more than once, as one of several laps, a
later climb is marked as the same as an earlier one (`ViewerModel.markRepeats`)
when two things hold:

- the shorter of the two is at least 60 % as long as the longer, and
- five places along the shorter, at 10, 30, 50, 70 and 90 % of its length, each
  lie within 80 m of a point of the longer.

The later climb is then not drawn as a flag on the map, and its row says
`same as` the earlier number. The earlier one carries all their numbers, such as
1·3.

## The colours of the gradient

A gradient falls into a band that begins at its threshold
(`GradePalette.swift`). There are two scales of the same eleven colours, and the
sport of the route says which one it is:

| Colour     | On a bike, from | On foot, from |
| ---------- | --------------- | ------------- |
| navy       | below −10 %     | below −30 %   |
| blue       | −10 %           | −30 %         |
| azure      | −6 %            | −20 %         |
| light blue | −2 %            | −10 %         |
| dark green | 0 %             | 0 %           |
| mint green | 2 %             | 5 %           |
| yellow     | 5 %             | 10 %          |
| salmon     | 8 %             | 15 %          |
| orange     | 11 %            | 20 %          |
| red        | 14 %            | 30 %          |
| purple     | 20 %            | 40 %          |

- The scale of a bike is fine between 2 and 14 %, where roads are and where
  every per cent costs much speed; steeper down than 10 % is all navy, since
  down is fast.
- On foot a gradient costs less (10 % take three tenths of the speed, see
  [Time estimate](time-estimate.md)), paths are steeper, and steep down is slow
  too, though less slow than steep up (see the
  [gradient rule](time-estimate.md#hiking-and-running-gradient-and-ascent-limit)).
  So the scale is wider and reaches as far down as up. Down to 10 % a descent is
  no slower than the flat: one light blue.
- The thresholds on foot are chosen from that model, not taken from a source.

## Waypoints along the track

A waypoint can have a saved `distance`: a position along the track, chosen for
one visit, even between recorded points (see
[A selected position along the track](file-format.md#a-selected-position-along-the-track)).
Without a valid saved distance, the nearest recorded track point supplies the
distance if it lies within the limit of the setting "Off the track beyond" (100
m, 250 m, 500 m or 1 km, default 1 km). A waypoint further away is **off the
track**: it has no kilometre and no times, is not shown in the elevation
profile, and comes last.

Two things follow from "the nearest point":

- On a track that passes a place twice, the waypoint has one place along it:
  that of the nearest point. The first wins a tie.
- Where the points of a track are far apart, as in a route of straight lines,
  the place can be off by up to half the distance between two points.

## What is not done

- The heights are not smoothed, except those GPeeks has fetched itself (see
  [Elevation data](elevation-data.md#smoothing)).

## Stretches

The whole track is cut into equally long **stretches** of about 100 m: the
length divided by 100, rounded down, at least 1 and at most 20 000 of them. The
height at each end of a stretch is interpolated between the heights of the track
points on either side of it. The gradient of a stretch is rise over run, in per
cent.

The stretches are the basis for everything that follows: the colours on the map,
the climbs, the time estimate, the surface, and day and night. On a track longer
than 2000 km they are longer than 100 m.

The elevation profile cuts the part it shows anew, into at most 400 pieces of at
least 50 m each (`GPXTrack.grades`), so that zooming in shows more. These pieces
are not the stretches: their length follows the part shown, not the whole track.

## Climb detection algorithm

`GPXLoader.detectClimbs` follows the heights at the ends of the stretches, in
travel order.

1. **From a low point to a peak.** From a low point the road is followed to the
   highest point reached before it drops again by more than a tolerance: a fifth
   of the height gained so far, but at least 10 m and at most 50 m. A short dip
   does not split a climb in two. While the road only goes down, the low point
   moves along with it.
2. **Where the climb begins.** The climb ends on the peak. Walking back from the
   peak, it begins at the place from which the road to the peak gains the most
   over what the minimum gradient alone would give. So a long, nearly flat
   approach is cut off, however far below the low point lies, and a flat part
   within the climb stays in as long as the road before it is steep enough to
   make up for it.
3. **What was cut off** may hold climbs of its own. It is searched for the part
   that gains the most over the minimum gradient, then the same for what lies
   before and after that part.
4. **What counts.** A climb is at least 500 m long, gains at least the minimum
   height and has at least the minimum average gradient. The length is fixed.
   Both minimums are settings: 100 m and 3 % unless changed. A route on foot has
   minimums of its own, since 3 % are hardly a climb there: 100 m and 5 % unless
   changed. The choices are 50, 100, 150, 200, 300 and 500 m for the height; 1,
   2, 3, 4, 5, 6 and 8 % for a bike; 3, 5, 8, 10, 12, 15 and 20 % on foot.
   Descents use the same two minimums. Cycling and hiking or running keep
   separate values, so changing one leaves the other.
5. The search goes on from the peak.

## Code reference

Distance, ascent and climb detection are in `GPXLoader`,
`Sources/GPeeks/GPX.swift`. The climb settings are `ClimbSettings` in
`Sources/GPeeks/TimeEstimate.swift`, and the same-climb check is
`ViewerModel.markRepeats` in `Sources/GPeeks/ViewerModel.swift`.
