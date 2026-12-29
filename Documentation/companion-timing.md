---
summary: >-
  How Companion forecasts arrival times, margins before cut-offs and daylight
  during a ride, with planned breaks counted in.
---

# Arrival times, breaks and daylight

The plan counts from the start of the route at the start time in the GPX. The
live forecast counts from the current route position at the current time. Both
use the same [moving times](companion-speed.md) and planned stops. Saved surface
matches affect the moving time on each stretch and therefore the arrival and
cut-off margin at every later waypoint.

## Time to a destination

```text
elapsed time = moving time × (1 + pause minutes per hour / 60)
             + remaining wait at the current stop
             + stops ahead strictly before the destination
arrival      = reference time + elapsed time
margin       = cut-off − arrival
```

The margin is the time left before a cut-off. The Mac calls it the reserve or
buffer.

Each model allows for regular pauses per hour of moving time, the setting
**Stopped time per hour**. The default is zero. At 6 minutes per hour, 90
minutes of riding add 9 minutes of pauses. A separate 15-minute stop before the
destination brings the total to 114 minutes.

A stop affects departure at its own waypoint and arrivals farther along the
track. All waypoints at one distance have the same arrival time. Their stops,
including those at hidden waypoints, accumulate for the next distance. A stop at
the finish cannot delay arrival there.

Without a start time the plan gives elapsed times only. Once a position is
available the device clock supplies the reference time. With an unfinished ride
and a position, the visible timeline refreshes on location updates and every 15
seconds. Standing still after a planned wait expires moves arrival times forward
even when the distance stays the same. At the finish the time of the final
reading fixes the result. The arrival and the margin no longer move with the
clock.

## Time remaining

The time remaining to the finish is the sum of three parts.

```text
stop allowance = moving time left × pause minutes per hour / 60
time remaining = moving time left + stop allowance + planned breaks ahead
ETA            = current time + time remaining
```

The planned breaks ahead include the remaining wait at the current waypoint.
Once a waypoint is behind the rider, its break no longer counts.

Companion rounds each running subtotal to the nearest minute. Each part is the
difference between two subtotals, so the parts always add up to the total. For
example, 8 h 01 min of moving time at 2 min per moving hour adds 16 minutes of
stop allowance. With an hour of planned breaks ahead, the time remaining is 9 h
17 min. At 07:10 that gives an ETA of 16:27.

## Changing a planned break

A break duration is the total time at the waypoint. On approach Companion
retains the last estimated departure. At
[arrival](companion-gps.md#matching-a-position-to-a-waypoint) it counts only the
time still to wait.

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
[alarm in Clock](companion-alarms.md#confirmation-and-platform-limits)
unchanged.

### Second approach to the same stop

Turning back beyond the [outer radius](companion-gps.md#the-two-radii), 150 m
with the default waypoint radius, can put the same waypoint ahead again. The
forecast then adds only the wait between the estimated return and the saved
departure. With a saved departure of 15:05, a return at 14:55 adds ten minutes.
A return at 15:10 adds none.

## Stop allowance during playback

The simulator, which replays a ride with simulated time and positions, assumes
continuous movement unless the rider takes a break. Its clock counts moving time
and the breaks taken. The forecast applies the hourly stop allowance to the
moving time left. Adding that allowance to the clock would count stops the rider
never took.

For example, a ride starts at 08:00 with 10 hours of moving time, 2 minutes of
stop allowance per moving hour and no planned breaks. The initial ETA is 18:20.
After five hours of uninterrupted riding at the expected pace, the clock reads
13:00. Five hours of moving time and 10 minutes of allowance remain, so the ETA
is now 18:10, ten minutes earlier.

## Cut-offs and time zones

A negative margin is late. A margin from zero to less than 20 minutes is tight.
Exactly 20 minutes is outside the warning range. The limit is fixed. The Mac
grades
[the reserve before a cut-off](times-and-daylight.md#the-reserve-before-a-cut-off)
by a different rule, in proportion to the time since the start. The smallest
upcoming margin among visible waypoints and the finish determines the critical
cut-off. A generous finish margin can coexist with a missed intermediate
cut-off.

The finish counts once, even when a waypoint lies at the final distance.
Companion uses the finish time in the settings of the route. If it is missing,
Companion uses the cut-off of the last visible waypoint at the final distance.
Editing or clearing this time changes the same finish margin in the timeline,
warnings and previews.

For example, a 30-minute stop at a waypoint reached at 18:15 gives a departure
of 18:45. The arrival at a later waypoint moves from 20:40 to 21:10. Against
that waypoint's cut-off of 20:50, the margin falls from +10 to −20 minutes.

Companion accepts GPX start times and cut-offs with seconds and an explicit zone
(`Z` or a numeric UTC offset). It does not use a value without seconds or
without a zone. The plan is then calculated as without that start or cut-off,
and Companion reports the value as invalid. Companion compares instants in
seconds. Waypoint details use the offset of the planned start, then the offset
of the cut-off if the start is missing, then the device time zone. An
[iPhone alarm](companion-alarms.md#departure-and-device-time) always uses device
local time.

## Daylight along the route

Before the first position fix the daylight preview uses the planned start and
the GPX daylight setting (`daynight`). Without that setting or without a start
time there is no preview. During the ride Companion combines observed distances
and times behind the rider with forecast times ahead. Observations for this
calculation last only for the current session. Earlier sections take the
earliest known colour: the part of the route before the first observed position
has the light in which the rider left that position.

With a time estimate, Companion interpolates time at whole kilometres according
to the share of moving time. Without a time estimate it uses the observed and
forecast positions only. During a break the time changes at a fixed position.
The sun's elevation at each time and place determines the light on the route.

| Solar elevation | Rising  | Falling   |
| --------------- | ------- | --------- |
| −6°             | Dawn    | Nightfall |
| −0.833°         | Sunrise | Sunset    |

These are the
[same thresholds as on the Mac](times-and-daylight.md#dusk-and-night-along-the-track).
Civil twilight runs from −6° up to but excluding −0.833°. Its length along the
route depends on the distance covered in that time. A change of light during a
stop falls on a single point of the route.

### Polar day, polar night and twilight

The sun can cross the same threshold twice without reaching the other one. The
date, time and position along the track determine the crossings. There is no
fixed latitude at which Companion switches to a polar calculation.

| Light over 24 hours                | Crossings in time order | Light along the route                                  |
| ---------------------------------- | ----------------------- | ------------------------------------------------------ |
| Midnight sun                       | None                    | Day throughout                                         |
| White night                        | Sunset, sunrise         | Twilight around midnight, with daylight on either side |
| Polar night with civil twilight    | Dawn, nightfall         | Twilight around midday, with night on either side      |
| Polar night below −6°              | None                    | Night throughout                                       |
| Sun between the thresholds all day | None                    | Twilight throughout                                    |

For example, at 69.65° N, 18.96° E near Tromsø on 21 December 2027 the model
gives dawn at about 08:31 UTC and nightfall at 12:53 UTC. The sun remains below
the sunrise threshold. Those 4 hours and 22 minutes are twilight. If a single
stop covers the entire interval, the ride resumes in the same light and no part
of the route lies in twilight.

### Sampling near a threshold

Companion normally checks the sun at intervals of up to five minutes. Near a
daily maximum or minimum a short period of daylight or night can fall between
two checks. When an interval starts less than 0.02° from either threshold,
Companion subdivides it into steps of at most one minute, subject to a total
limit of 2,880 steps between each pair of route samples. The route samples are
the observed and forecast positions with their times and, with a time estimate,
the whole kilometres between them. Once a pair has used its limit, its remaining
intervals stay undivided, and a pair more than ten days apart is checked less
often than every five minutes. Companion interpolates the crossing time between
successive checks. A shorter excursion that falls entirely between checks can
still go undetected.

## Code reference

In `Companion/src/lib/`, `forecast.ts` calculates arrivals and margins,
`position.ts` retains the departure on approach and `daylight.ts` calculates the
times and positions of the solar events.
