# Distance, ascent and climbs

Distance is measured along the route on the map; ascent and descent count height
changes of at least 3 m to reduce recording noise. These rules can give
different totals from another app.

A climb normally needs at least 500 m of length and 100 m of ascent, with an
average gradient of 3 % for cycling or 5 % on foot. You can change the minimum
ascent and gradient in the settings. The steepest gradient shown for a climb is
its steepest 200 m, rather than a single point.

The sections below explain the displayed values and waypoint distances first.
The exact subdivision and climb search follow as a reference.

## Distance

The distance of a point is the sum of the great-circle distances between the
points before it (haversine, with an Earth of 6371 km radius). Heights do not
count: a kilometre is a kilometre on the map.

A file can have several segments (`<trkseg>`, or several `<trk>` or `<rte>`; a
`<rte>` beside a `<trk>` is the plan of the track and left out). They are one
route, one after the other. The gap between the end of one and the start of the
next is not counted. The map draws it as a dashed curve in the plain colour of
the track, whatever the line is coloured by: a cubic Bézier curve that leaves in
the direction the one segment ends in and arrives in the one the next begins in,
each taken over its last or first 200 m, with arms a third of the gap long.
Neither the colours of the line nor the profile take any part of it.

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
sport. Small dips can remain within a climb, while a long, nearly flat approach
is cut off.

The **steepest gradient** of a climb is that of its steepest 200 m: two
stretches.

**Descents** are found by the same search on the profile turned upside down,
with the same two minimums. Their gain and their gradients are negative.

Climbs and descents are numbered from 1, each in route order.

### Category

The category is worked out the common way, from the length in metres times the
average gradient in per cent. Only climbs with an average of 3 % or more have
one. It is a thing of road racing: on a route on foot no climb has a category.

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

The map then has one label for all of them, with all their numbers ("1·3"). The
list has each.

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
  every per cent costs much speed; steeper down than 10 % is all one blue, since
  down is fast.
- On foot a gradient costs less (10 % take three tenths of the speed, see
  [Time estimate](time-estimate.md)), paths are steeper, and steep down is as
  slow as steep up. So the scale is wider and reaches as far down as up. Down to
  10 % a descent is no slower than the flat: one light blue.
- The thresholds on foot were chosen on 9 December 2026 from that model, not
  from a source.

On the map, neighbouring points whose stretch falls into the same band are one
line.

Only climbs and descents that are coloured have these colours. The rest of the
track is neutral or, where the surface is shown, in the colours of its
[surface](surface.md): the gradient lies on the surface.

## Waypoints along the track

A waypoint's place along the track is the distance of the track point nearest to
it, if that point is within the limit of the settings (100 m, 250 m, 500 m or 1
km; 1 km unless changed). A waypoint further away is **off the track**: it has
no kilometre and no times, and comes last.

Two things follow from "the nearest point":

- On a track that passes a place twice, the waypoint has one place along it:
  that of the nearest point, whichever pass that is.
- Where the points of a track are far apart, as in a route of straight lines,
  the place can be off by up to half the distance between two points.

## What is not done

- The heights are not smoothed, except those GPeeks has fetched itself (see
  [Elevation data](elevation-data.md)).
- A gap between two segments shows as a wall in the profile where the heights on
  its two sides differ (see [Known issues](known-issues.md)).

## Stretches

The whole track is cut into equally long **stretches** of about 100 m: the
length divided by 100, rounded down, at least 1 and at most 20 000 of them. The
height at each end of a stretch is read from the profile between the two points
around it. The gradient of a stretch is rise over run, in per cent.

The stretches are the basis for everything that follows: the colours on the map,
the climbs, the time estimate, the surface, and day and night. On a track longer
than 2000 km they are longer than 100 m.

The elevation profile cuts the part it shows anew, into at most 400 stretches of
at least 50 m each (`GPXTrack.grades`), so that zooming in shows more.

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
   height and has at least the minimum average gradient. Both minimums are
   settings: 100 m and 3 % unless changed (50 to 500 m, 1 to 8 %). A route on
   foot has minimums of its own, since 3 % are hardly a climb there: 100 m and 5
   % unless changed (50 to 500 m, 3 to 20 %). The choices are 50, 100, 150, 200,
   300 and 500 m for both; 1, 2, 3, 4, 5, 6 and 8 % for a bike; 3, 5, 8, 10, 12,
   15 and 20 % on foot. The app keeps the two pairs apart (`ClimbSettings`), so
   changing one leaves the other.
5. The search goes on from the peak.

## Code reference

Distance, ascent and climb detection are in `GPXLoader`,
`Sources/GPeeks/GPX.swift`.
