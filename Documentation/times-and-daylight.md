---
summary: >-
  How GPeeks works out the time of day at each waypoint, the reserve before a
  cut-off, the stages, and day and night along a route.
---

# Times of day, daylight and stages

With a start time, GPeeks shows when the athlete is expected at each waypoint,
how much reserve remains before a cut-off, and which parts of the route fall in
daylight, twilight or night. Without one, it shows elapsed time instead of clock
times.

Arrival includes moving time, regular breaks and earlier planned stops. All
clock times use the time zone at the start of the route, even when the route
crosses into another zone. Until the zone is found, or without a network, the
Mac’s time zone is used.

For example, a place reached after 4 hours in motion, with 10 minutes of stopped
time per hour and a planned stop of 30 minutes before it, is reached at 13:10
when the route starts at 08:00. See [Time estimate](time-estimate.md) for how
moving time is calculated.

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
elapsed = moving time · (1 + stopped time per hour / 60) + planned stops before this place
```

- **Moving time** is what the time estimate gives up to there: the time in
  motion, which the interface calls riding time, walking time or running time by
  the sport. What follows is the same for every sport.
- **Stopped time per hour** is a setting of the route, in minutes: the stops
  nobody plans. They are spread evenly over the moving time. It is 0 min unless
  the route sets another value.
- **Planned stops** are those of the waypoints: a meal, a sleep. A stop counts
  from its waypoint on, not at it: on arriving there, it is still to come.

A waypoint that is off the track has no time. A hidden waypoint still counts
with its stop.

## The reserve before a cut-off

A waypoint can have a cut-off: when the athlete has to be through at the latest.
When a cut-off is switched on, GPeeks proposes one an hour after the estimated
arrival, rounded up to the half hour. A waypoint off the track has no arrival,
so its proposal is an hour after the start, rounded in the same way. Without a
start time, the proposal is a day and an hour after the moment the cut-off is
switched on, rounded in the same way. The proposal can be changed. The reserve,
called the buffer in the app, is the cut-off less the estimated arrival.

**Reserve**

: **Read as**

negative

: **late**: the estimate misses the cut-off

less than the larger of 15 minutes and a tenth of the time since the start

: **tight**: being a tenth slower than planned would miss it

more

: **ok**

Without a start time there is no arrival to compare with, and so no reserve. A
waypoint off the track has no arrival either, so its cut-off has no reserve.

The finish can have a cut-off too, which the interface calls the finish time:
when the finish closes, as the event gives it. Its reserve is read in the same
way. Set, it starts as a waypoint's does, from the estimated arrival at the
finish.

### Cut-offs and the start

The cut-offs follow the start's day, not its time: moving the start to another
day moves every cut-off by as many days, at the same time of day, the finish's
and those of the waypoints, hidden ones too. Another time on the same day moves
none: the cut-offs come from the rules of the event, and a start corrected by
ten minutes does not change them. Undo takes back the start and the cut-offs it
moved in one step. Setting a start where there was none moves nothing.

With a start, no cut-off can be chosen before it. A cut-off that cannot be is
left as it is, and GPeeks says what is wrong with it. Such a cut-off is

- a waypoint's before the start or after the finish closes, hidden and off-track
  waypoints included;
- a shown waypoint's on the track that is earlier than the cut-off of a shown
  waypoint before it on the route;
- the finish's before the start, or earlier than the cut-off of any waypoint,
  hidden or not.

A file can bring such times, written by another program, an assistant or by
hand; GPeeks does not change them by itself.

A start or cut-off in the file that cannot be read counts as none, and GPeeks
says so with the text the file has. A time of day without the offset of its zone
(`2027-07-23T08:00:00`) is said as such: GPeeks does not guess the zone. Setting
a time in its place ends the warning, and saving leaves the unreadable text out
of the file.

## Stages

A stage is a part of the track that ends at a waypoint marked as the end of a
stage. The last stage ends at the finish.

- **By its kind**, a stage ends at a checkpoint, at food, at lodging, at
  camping, at a ferry and at transport (a train, a bus, a cable car): where the
  athlete has to be by some time, eats, sleeps or waits for a departure. Water,
  shop, toilet, shelter, turnaround, summit, danger, parking, gas station and
  other waypoints are on the way.
- **By hand**, any waypoint can be set to end a stage, or not to.
- A hidden waypoint ends none, and neither does one off the track.
- A stage is at least 50 m long: a checkpoint at the start, or two at the same
  place, end no stage of their own.
- Without any waypoint that ends a stage there are no stages, and so no stage to
  the finish.

## Day and night

Moving time at night counts movement within the spans of night, as defined
below, excluding twilight and stops. The calculation uses the sun above a level
horizon; surrounding hills are not included, so a valley can lose direct
sunlight earlier.

### Dusk and night along the track

For the middle of every stretch of the track (about 100 m), GPeeks takes the
time the athlete is there and the height of the sun there and then:

**Sun**

: **The stretch is**

above −0.833°

: in daylight

between −0.833° and −6°

: at **dusk or dawn**

below −6°

: at **night**

−0.833° is where the upper edge of the sun is on the horizon, with the bending
of its light by the air. −6° is the end of civil twilight, about when a light is
needed to see the road.

Neighbouring stretches of the same kind (dusk or dawn, or night) form one span.
A planned stop moves the times of everything after it, so the sun stands
differently there: a night slept through at a waypoint is no night on the road.

**Moving time at night** (riding, walking or running time at night) is the
moving time within the spans of night. Dusk and dawn do not count, and neither
do stops.

### Sunset and sunrise

A sunset or sunrise is where the upper edge of the sun passes the horizon along
the athlete's way through place and time. GPeeks looks at the end of every
stretch, and at least every five minutes in between, so a stop is looked at too:
a night slept through has its sunset and its sunrise. The moment itself is read
between the two looks around it, in proportion to the height of the sun at each.

## Calculation and code reference

### Time-zone lookup

The zone is asked of Apple's geocoder, for the first point of the track. The
answer is stored under the start's position rounded to the half degree of
latitude and of longitude, and a later track starting in the same square takes
its zone from there without a request. The store is kept between launches. Until
the answer is there, and without a network, times are in the zone of the Mac.

An answer that arrives after another file has been opened is ignored and not
stored, also when the newer file took its zone from the store. The answer is
applied on the main actor.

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

Daylight sums the planned stops once per recalculation, into a running total
along the track. Each query then reads the total of the stops before its
distance, so each stretch needs one lookup rather than a sum over every
waypoint. The arrival rule is the same: hidden stops count, and off-track
waypoints do not.

`just mac benchmark calculations` measures this calculation by itself, without
drawing and file I/O, so its result is not the response time of the interface.
