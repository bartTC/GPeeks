# Arrival times, breaks and daylight

The plan counts from the start of the route at the start time in the GPX. The
live forecast counts from the current route position at the current time. Both
use the same [moving times](companion-speed.md) and planned stops.

## Time to a destination

```text
elapsed time = moving time × (1 + pause minutes per hour / 60)
             + remaining wait at the current stop
             + stops ahead strictly before the destination
arrival      = reference time + elapsed time
margin       = cut-off − arrival
```

Each model allows for regular pauses per hour of moving time. The default is
zero. At 6 minutes per hour, 90 minutes of riding add 9 minutes of pauses. A
separate 15-minute stop before the destination brings the total to 114 minutes.

A stop affects departure at its own waypoint and arrivals farther along the
track. All waypoints at one distance have the same arrival time. Their stops,
including those at hidden waypoints, accumulate for the next distance. A stop at
the finish cannot delay arrival there.

Without a start time the plan gives elapsed times only. Once a position is
available the device clock supplies the reference time. With an unfinished ride
and a position, the visible timeline refreshes on location updates and every 15
seconds. Standing still after a planned wait expires moves arrival times forward
even when the distance stays the same. At the finish the time of the final
reading fixes the result.

## Time remaining

The position arrow on the timeline opens the overview. Where the arrow overlaps
a waypoint pin, a tap offers the waypoint details first and the overview second.
This includes **Start** and **Finish**. The waypoint name still opens its
details directly. After the ride ends, the overview shows **Arrival** from the
final position reading in place of **ETA** and omits the time remaining.

**ETA** is the forecast arrival at the finish. **Stop allowance** applies the
GPX rate to the moving time left. **Upcoming planned breaks** includes the
remaining wait at the current waypoint and the planned stops still ahead. Once a
waypoint is behind you, the time spent there has no separate entry.

The overview rounds each subtotal to the nearest minute and shows how much each
step adds. For example, 8 h 01 min of moving time at 2 min per moving hour adds
16 minutes of stop allowance. With an hour of planned breaks ahead, **Time
remaining** is 9 h 17 min. At 07:10 that gives an ETA of 16:27.

## Changing a planned break

A break duration is the total time at the waypoint. On approach Companion
retains the last estimated departure. At [arrival](companion-gps.md) it counts
only the time still to wait.

```text
remaining wait = max(0, estimated departure − current time)
```

A first reading at the waypoint may come several minutes after arrival. If there
is no departure estimate, Companion adds no wait and marks the forecast as
approximate (≈). An explicit change to the break uses the arrival implied by the
previous estimate, or the first observation there if that estimate is missing.

For an arrival at 17:00, shortening an eight-hour break to six hours at 19:00
gives a departure of 23:00 and four hours left. Leaving early discards the
unused wait. A change to the plan leaves any
[alarm in Clock](companion-alarms.md) unchanged.

### Second approach to the same stop

Turning back beyond the outer radius can put the same waypoint ahead again. The
forecast then adds only the wait between the estimated return and the saved
departure. With a saved departure of 15:05, a return at 14:55 adds ten minutes.
A return at 15:10 adds none.

## Stop allowance during playback

The simulator assumes continuous movement unless you take a break. Its clock
counts moving time and the breaks you take. The forecast applies the hourly stop
allowance to the moving time left. Adding that allowance to the clock would
count stops the rider never took.

For example, a ride starts at 08:00 with 10 hours of moving time, 2 minutes of
stop allowance per moving hour and no planned breaks. The initial ETA is 18:20.
After five hours of uninterrupted riding at the expected pace, the clock reads
13:00. Five hours of moving time and 10 minutes of allowance remain, so the ETA
is now 18:10, ten minutes earlier.

The website's MSR 2027 example has an hourly allowance of zero. The planned hour
at Röbel is a separate waypoint break. Playback continues through the waypoint
unless you take a break there.

## Cut-offs and time zones

A negative margin is late. A margin from zero to less than 20 minutes is tight.
Exactly 20 minutes is outside the warning range. The smallest upcoming margin
among visible waypoints and the finish determines the critical cut-off. A
generous finish margin can coexist with a missed intermediate cut-off.

For example, a 30-minute stop at 18:15 gives a departure of 18:45. A later
arrival moves from 20:40 to 21:10. Against a 20:50 cut-off, the margin falls
from +10 to −20 minutes.

Companion accepts GPX start times and cut-offs with seconds and an explicit zone
(`Z` or a numeric UTC offset). Companion compares instants in seconds. Waypoint
details use the offset of the planned start, then the offset of the cut-off if
the start is missing, then the device time zone. An
[iPhone alarm](companion-alarms.md) always uses device local time.

## Daylight along the route

Before the first position fix the daylight preview uses the planned start and
the GPX daylight setting. During the ride Companion combines observed distances
and times behind the rider with forecast times ahead. Observations for this
calculation last only for the current session. Earlier sections take the
earliest known colour.

With a time estimate, Companion interpolates time at whole kilometres according
to the share of moving time. During a break the time changes at a fixed
position. The sun's elevation at each time and place determines the light on the
route.

| Solar elevation | Rising  | Falling   |
| --------------- | ------- | --------- |
| −6°             | Dawn    | Nightfall |
| −0.833°         | Sunrise | Sunset    |

These are the [same thresholds as on the Mac](times-and-daylight.md). Civil
twilight runs from −6° up to but excluding −0.833°. Its length on the timeline
depends on the distance covered. A change from day to night or night to day
during a stop appears as a narrow stripe.

![Evening twilight from sunset at 21:21 to nightfall at 22:09. Morning twilight from dawn at 04:22 to sunrise at 05:08.](companion-twilight.svg)

The evening interval in the diagram lasts 48 minutes and the morning interval 46
minutes. The dots between the two marks have no fixed time value.

### Polar day, polar night and twilight

The sun can cross the same threshold twice without reaching the other one. The
date, time and position along the track determine the crossings. There is no
fixed latitude at which Companion switches to a polar calculation.

| Light over 24 hours                | Crossings in time order | Result on the timeline                                 |
| ---------------------------------- | ----------------------- | ------------------------------------------------------ |
| Midnight sun                       | None                    | Day throughout                                         |
| White night                        | Sunset, sunrise         | Twilight around midnight, with daylight on either side |
| Polar night with civil twilight    | Dawn, nightfall         | Twilight around midday, with night on either side      |
| Polar night below −6°              | None                    | Night throughout                                       |
| Sun between the thresholds all day | None                    | Twilight throughout                                    |

For example, at 69.65° N, 18.96° E near Tromsø on 21 December 2027 the model
gives dawn at about 08:31 UTC and nightfall at 12:53 UTC. The sun remains below
the sunrise threshold. Those 4 hours and 22 minutes appear as a band of
twilight. If a single stop covers the entire interval, the ride resumes in the
same light. There is no band, stripe or pair of labels at that position.

### Sampling near a threshold

Companion normally checks the sun at intervals of up to five minutes. Near a
daily maximum or minimum a short period of daylight or night can fall between
two checks. When an interval starts less than 0.02° from either threshold,
Companion subdivides it into steps of at most one minute, subject to a total
limit of 2,880 steps between each pair of route samples. It interpolates the
crossing time between successive checks. A shorter excursion that falls entirely
between checks can still go undetected.

## Code reference

In `Companion/src/lib/`, `forecast.ts` calculates arrivals and margins,
`position.ts` retains the departure on approach and `daylight.ts` calculates the
times and positions of the solar events.
