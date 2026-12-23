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

The cycling model allows for regular pauses per hour of moving time. The default
is zero. At 6 minutes per hour, 90 minutes of riding add 9 minutes of pauses. A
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

With a cycling estimate, Companion interpolates time at whole kilometres
according to the share of moving time. During a break the time changes at a
fixed position. The calculation samples the sun's elevation at intervals of up
to five minutes, subject to a limit of 2,880 steps per pair of samples.

| Solar elevation | Rising | Falling |
| -- | -- | -- |
| −6° | Dawn | Nightfall |
| −0.833° | Sunrise | Sunset |

These are the [same thresholds as on the Mac](times-and-daylight.md). The
interval between crossings is civil twilight. Its length on the timeline depends
on the distance covered. A whole twilight at one stop appears as a narrow
stripe.

![Evening twilight from sunset at 21:21 to nightfall at 22:09. Morning twilight from dawn at 04:22 to sunrise at 05:08.](companion-twilight.svg)

The evening interval in the diagram lasts 48 minutes and the morning interval 46
minutes. The dots between the two marks have no fixed time value.

## Code reference

In `Companion/src/lib/`, `forecast.ts` calculates arrivals and margins,
`position.ts` retains the departure on approach and `daylight.ts` calculates the
times and positions of the solar events.
