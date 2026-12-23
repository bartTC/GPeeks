# Times of day, daylight and stages

Set a start time to see when you are expected at each waypoint, how much reserve
remains before a cut-off, and which parts of the route fall in daylight,
twilight or night. Without a start time, GPeeks shows elapsed time instead of
clock times.

Arrival includes movement time, regular breaks and earlier planned stops. All
clock times use the time zone at the start of the route, even when the route
crosses into another zone. Until the zone is found, or without a network, the
Mac’s time zone is used.

For example, starting at 08:00 with 4 hours in motion, 10 minutes of breaks per
hour and a 30-minute earlier stop gives an arrival at 13:10. See
[Time estimate](time-estimate.md) for how movement time is calculated.

## The time of day

With a start time, the time of day at a place is the start plus the time since
the start. Without one, GPeeks shows the time since the start instead ("after
5:40 h").

### The time zone

All times of a route are shown in **one** time zone: that at the start of the
track, not that of the Mac. A route in New Zealand has New Zealand's times on a
Mac in Germany. A route that crosses into another time zone keeps the zone of
its start.

## The time since the start

At a distance along the track, the time since the start is

```text
elapsed = moving time · (1 + breaks per hour / 60) + planned stops before this place
```

- **Moving time** is what the time estimate gives up to there: the time in
  motion, which the interface calls riding time, walking time or running time by
  the sport. What follows is the same for every sport.
- **Breaks per hour** is a setting of the route, in minutes: the stops nobody
  plans. They are spread evenly over the moving time.
- **Planned stops** are those of the waypoints: a meal, a sleep. A stop counts
  from its waypoint on, not at it: on arriving there, it is still to come.

A waypoint that is off the track has no time. A hidden waypoint still counts
with its stop.

## The reserve before a cut-off

A waypoint can have a cut-off: when the athlete has to be through at the latest.
One that is set starts an hour after the estimated arrival, rounded up to the
half hour; at a waypoint off the track an hour after the start, and without a
start time a day and an hour from now. The reserve is the cut-off less the
estimated arrival.

| Reserve                                                                       | Read as                                                    |
| ----------------------------------------------------------------------------- | ---------------------------------------------------------- |
| negative                                                                      | **late**: the estimate misses the cut-off                  |
| less than a tenth of the time since the start, and never less than 15 minutes | **tight**: being a tenth slower than planned would miss it |
| more                                                                          | **ok**                                                     |

Without a start time there is no arrival to compare with, and the cut-off itself
is shown.

The start and the finish are the first and the last row of the list of
waypoints, whatever waypoints the route has; a click opens their editor, as a
waypoint's. The start's row has its day, time and zone, the finish's the length
of the track, the arrival and the finish's cut-off with its reserve.

The finish can have a cut-off too, which the interface calls the finish time:
when the finish closes, as the event gives it. It is set in its row. Its reserve
is read in the same way, and it is shown on the finish's label on the map, at
the right end of the profile, in the last row of the table of stages and in the
route plan. Set, it starts as a waypoint's does, from the estimated arrival at
the finish.

The three times are set in the same way: where there is none, the editor has a
button (Set Start Time, Set Finish Time, and Set Cut-off Time for a waypoint),
and where there is one, its date and time with a button that takes it away.

### Cut-offs and the start

The cut-offs follow the start's day, not its time: moving the start to another
day moves every cut-off by as many days, at the same time of day, the finish's
and those of the waypoints, hidden ones too. Another time on the same day moves
none, so that a start corrected by ten minutes leaves the cut-offs that were set
from the event's rules alone. It is one step to undo. Setting a start where
there was none moves nothing.

With a start, no cut-off can be chosen before it. A cut-off that cannot be is
left as it is, and GPeeks says so: in the row and the editor of the waypoint or
the finish, and with ⚠ beside the buffer in the table of stages, whose tooltip
says what is wrong. Such a cut-off is

- a waypoint's before the start, after the finish closes, or earlier than the
  cut-off of a waypoint before it on the route (shown waypoints on the track
  only);
- the finish's before the start, or earlier than a waypoint's cut-off.

A file can bring such times, written by another program, an agent or by hand;
GPeeks does not change them by itself.

A start or cut-off in the file that cannot be read counts as none, and GPeeks
says so with the text the file has: in the row of the start, the finish or the
waypoint, in its editor and in the table of stages. A time of day without the
offset of its zone (`2027-07-23T08:00:00`) is said as such: GPeeks does not
guess the zone. Setting a time in its place ends the warning, and saving leaves
the unreadable text out of the file.

## Stages

A stage is a part of the track that ends at a waypoint marked as the end of a
stage, or at the finish.

- **By its kind**, a stage ends at a checkpoint, at food, at lodging, at a
  campsite, at a ferry and at other transport (a train, a bus, a cable car):
  where the athlete has to be by some time, eats, sleeps or waits for a
  departure. Water, shops, summits and warnings are on the way.
- **By hand**, any waypoint can be set to end a stage, or not to, in its editor.
- A hidden waypoint ends none, and neither does one off the track.
- A stage is at least 50 m long: a checkpoint at the start, or two at the same
  place, end no stage of their own.
- Without any such waypoint there are no stages.

The table of stages has, in the order the athlete meets them: the start, with
the start time; each stage at the time of arriving at its end, the last of them
the finish; each planned stop below its waypoint; and with day and night
switched on each sunset and sunrise.

## Day and night

Night-time totals count movement at night, excluding twilight and stops. The
calculation uses the sun above a level horizon; surrounding hills are not
included, so a valley can lose direct sunlight earlier.

### Dusk and night along the track

For the middle of every stretch of the track (about 100 m), GPeeks takes the
time the athlete is there and the height of the sun there and then:

| Sun                     | The stretch is      |
| ----------------------- | ------------------- |
| above −0.833°           | in daylight         |
| between −0.833° and −6° | at **dusk or dawn** |
| below −6°               | at **night**        |

−0.833° is where the upper edge of the sun is on the horizon, with the bending
of its light by the air. −6° is the end of civil twilight, about when a light is
needed to see the road.

Neighbouring stretches of the same kind are one span. A stop moves everything
after it: a night slept through at a waypoint is no night on the road.

**Moving time at night** (riding, walking or running time at night in the table
of stages) is the moving time within the spans of night. Dusk and dawn do not
count, and neither do stops.

### Sunset and sunrise

A sunset or sunrise is where the upper edge of the sun passes the horizon along
the athlete's way through place and time. GPeeks looks at the end of every
stretch, and at least every five minutes where a step takes longer, which is at
a stop: a night slept through has its sunset and its sunrise. The moment itself
is read between the two looks around it.

## Calculation and code reference

### Time-zone lookup

The zone is asked of Apple's geocoder, for the first point of the track, and
remembered by the half degree of latitude and longitude, so that a place nearby
needs no network again. Until the answer is there, and without a network, times
are in the zone of the Mac.

A response from an earlier file generation is ignored, including when a newer
file uses a cached zone. Callbacks apply their results on the MainActor.

Cut-offs, the finish's among them, and the start time are written into the file
with the offset of that zone.

### Where the sun stands

`Sun.elevation` gives the height of the sun above the horizon for a place and a
time, from the low-precision formulas of the Astronomical Almanac. It is good to
about a tenth of a degree, which is a minute of sunrise time. The height of the
place and the hills around it are not in it: in a valley the sun is gone sooner.

The daylight calculation is in `Sources/GPeeks/DaylightPlan.swift`, the sun
position in `Sun.swift`, and stages in `Stages.swift`. Elapsed times and
cut-offs are in `ViewerModel.swift`.

## Calculation cost

Daylight uses `PlannedStops` to build cumulative stop times once per
recalculation. Each later query finds the first stop at or beyond its distance
and uses the accumulated time before it. This keeps the same arrival rule,
including hidden stops and excluding off-track waypoints, without summing every
waypoint again for every stretch.

On the generated release benchmark (20,001 points, 20,000 stretches, 1,000
stops), median daylight calculation time fell from about 66.6 ms to 6.2 ms on 10
December 2026. This is a local calculation measurement, excluding drawing and
file I/O, not a guarantee of total UI response time.
`just benchmark-calculations` reproduces the input and measurement.
