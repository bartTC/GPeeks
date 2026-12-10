# Times of day, daylight and stages

How GPeeks gets from a time in motion to a time of day at every place of the route, to the reserve
before a cut-off, to day and night, and to the stages. The riding time itself is in
[`time-estimate.md`](time-estimate.md). The code is at the end of `Sources/GPeeks/ViewerModel.swift`, in `Sun.swift`
and in `Stages.swift`.

## The time since the start

At a distance along the track, the time since the start is

```text
elapsed = riding time · (1 + breaks per hour / 60) + planned stops before this place
```

- **Riding time** is what the time estimate gives up to there: the time in motion, which the interface calls walking time or running time for a route on foot. What follows is the same for every sport.
- **Breaks per hour** is a setting of the route, in minutes: the stops nobody plans. They are
  spread evenly over the riding time.
- **Planned stops** are those of the waypoints: a meal, a sleep. A stop counts from its waypoint
  on, not at it: on arriving there, it is still to come.

A waypoint that is off the track has no time. A hidden waypoint still counts with its stop.

## The time of day

With a start time, the time of day at a place is the start plus the time since the start. Without
one, GPeeks shows the time since the start instead ("after 5:40 h").

### The time zone

All times of a route are shown in **one** time zone: that at the start of the track, not that of
the Mac. A route in New Zealand has New Zealand's times on a Mac in Germany. A route that crosses
into another time zone keeps the zone of its start.

The zone is asked of Apple's geocoder, for the first point of the track, and remembered by the
half degree of latitude and longitude, so that a place nearby needs no network again. Until the
answer is there, and without a network, times are in the zone of the Mac.

Cut-offs and the start time are written into the file with the offset of that zone.

## The reserve before a cut-off

A waypoint can have a cut-off: when the rider has to be through at the latest. The reserve is
the cut-off less the estimated arrival.

| Reserve | Read as |
| --- | --- |
| negative | **late**: the estimate misses the cut-off |
| less than a tenth of the time since the start, and never less than 15 minutes | **tight**: being a tenth slower than planned would miss it |
| more | **ok** |

Without a start time there is no arrival to compare with, and the cut-off itself is shown.

## Day and night

### Where the sun stands

`Sun.elevation` gives the height of the sun above the horizon for a place and a time, from the
low-precision formulas of the Astronomical Almanac. It is good to about a tenth of a degree, which
is a minute of sunrise time. The height of the place and the hills around it are not in it: in a
valley the sun is gone sooner.

### Dusk and night along the track

For the middle of every stretch of the track (about 100 m), GPeeks takes the time the rider is
there and the height of the sun there and then:

| Sun | The stretch is |
| --- | --- |
| above −0.833° | in daylight |
| between −0.833° and −6° | at **dusk or dawn** |
| below −6° | at **night** |

−0.833° is where the upper edge of the sun is on the horizon, with the bending of its light by the
air. −6° is the end of civil twilight, about when a light is needed to see the road.

Neighbouring stretches of the same kind are one span. A stop moves everything after it: a night
slept through at a waypoint is no night ridden.

**Riding time at night**, in the table of stages, is the riding time within the spans of night.
Dusk and dawn do not count, and neither do stops.

### Sunset and sunrise

A sunset or sunrise is where the upper edge of the sun passes the horizon along the rider's way
through place and time. GPeeks looks at the end of every stretch, and at least every five minutes
where a step takes longer, which is at a stop: a night slept through has its sunset and its
sunrise. The moment itself is read between the two looks around it.

## Stages

A stage is a part of the track that ends at a waypoint marked as the end of a stage, or at the finish.

- **By its kind**, a stage ends at a checkpoint, at food and at lodging: where the rider has to be
  by some time, eats or stays for long. Water, shops and warnings are on the way.
- **By hand**, any waypoint can be set to end a stage, or not to, in its editor.
- A hidden waypoint ends none, and neither does one off the track.
- A stage is at least 50 m long: a checkpoint at the start, or two at the same place, end no stage
  of their own.
- Without any such waypoint there are no stages.

The table of stages has, in the order the rider meets them: the start, with the time the ride
begins; each stage at the time of arriving at its end, the last of them the finish; each planned
stop below its waypoint; and with day and night switched on each sunset and sunrise.
