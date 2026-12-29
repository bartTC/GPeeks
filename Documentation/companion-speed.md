---
summary: >-
  How Companion works out the moving time of a ride, and how a manual moving
  average corrects it.
---

# Speed and moving time

The moving average is the speed assumed for the whole ride while moving. It
comes from the time estimate for the route or, after a manual correction, from
the rider. It excludes breaks. A new GPS position changes the distance still to
ride and the predicted arrival times. The average stays fixed until a manual
correction replaces it.

## Cycling model

Companion uses the Mac's [cycling model](time-estimate.md). It calculates the
time for each stretch from the heights, surface and settings in the
[GPX file](companion.md). The settings describe the rider and bike for this
particular ride.

**Input**

: **Effect on moving time**

Average power (`power`, W)

: Power available at the start. The drivetrain transmits 97% of the available
power.

System weight (`mass`, kg)

: Rider, bike and luggage together. Mass affects both gravity and rolling
resistance.

Bike type (`bike`)

: Determines aerodynamic drag and rolling resistance, with the
[values of the Mac](time-estimate.md#bike-constants-and-types). The four types
are road, gravel, loaded and mountain. The Mac labels the loaded type Touring
bike / bikepacking.

Elevation (`ele`, m)

: The height of each track point. The estimate interpolates between the
[valid heights](companion.md#distance-and-elevation). The change in height
divided by the length of the stretch gives its gradient.

Fatigue (`fatigue`, % per moving hour)

: Reduces available power linearly to a minimum of 60% of the initial power. The
default loss is 1% per hour.

Downhill limit (`maxspeed`, km/h)

: Defaults to 45 km/h. On descents steeper than 8% the limit drops by 30%.

Speed correction (`offset`, km/h)

: Added on each stretch after the downhill limit. The default is zero.

The route is divided into equal stretches of about 100 m, with at least one and
at most 20,000 stretches. Companion interpolates heights at their boundaries and
solves for the speed at which power balances air resistance, rolling resistance
and gravity. The minimum speed after correction is 1 m/s.

Each stretch contributes its length divided by its speed to **moving time**. The
sum gives the time for the whole route. For example, 10 km at 15 km/h take 40
minutes and 10 km at 30 km/h take 20 minutes. The average over the 20 km is 20
km/h. The arithmetic mean of the speeds, 22.5 km/h, gives too little weight to
the slower stretch.

## Hiking and running

The GPX sport selects the
[Mac model for hiking and running](time-estimate.md#hiking-and-running-gradient-and-ascent-limit).
The route uses the same stretches as cycling. It uses the following initial
values for missing or invalid fields. A field is invalid when it is no plain
number or lies below its minimum: 0.1 km/h for `flatspeed`, 1 m/h for
`climbrate` and 0 for `fatigue` and `pause`. The Mac can remember different
personal settings: it fills such a field with the value last used for that
sport.

| Setting                         | Hiking             | Running               |
| ------------------------------- | ------------------ | --------------------- |
| Flat speed (`flatspeed`)        | 4.5 km/h           | 10 km/h (6:00 min/km) |
| Maximum ascent (`climbrate`)    | 300 m/h            | 600 m/h               |
| Fatigue (`fatigue`)             | 1% per moving hour | 1% per moving hour    |
| Speed correction (`offset`)     | 0 km/h             | 0 km/h                |
| Stopped time per hour (`pause`) | 0 min/h            | 0 min/h               |

Speed peaks at a 5% descent. Steeper descents and climbs slow the pace. Uphill,
the ascent limit can reduce speed further: the speed is at most the maximum
ascent divided by the gradient, 1.5 km/h at 300 m/h and 20%. A 100 m stretch at
20% gains 20 m. At 300 m/h that takes at least four minutes before the speed
correction. Fatigue reduces both the flat speed and the ascent limit by the same
share, down to 60% of their starting values. The model then adds the correction
and applies a minimum of 0.9 km/h. The gradient curve comes from walking and can
overstate how much gentle slopes slow a runner.

For running, the moving average is a pace in minutes and seconds per kilometre
or mile for the whole route. A flat speed of 10 km/h gives 6:00 min/km on level
ground without fatigue. A correction to 6:30 min/km corresponds to 390 seconds
per kilometre. Companion keeps the full precision of the conversion for the
moving average. The flat pace in the file (`flatspeed`) is a separate value,
which the Mac writes
[rounded to a thousandth of a km/h](time-estimate.md#input-limits-and-storage).
Confirming the displayed pace unchanged preserves the original estimate.

## Saved surface

Companion reads [surface matches](file-format.md#saved-surface) from the GPX and
uses the class at the midpoint of each stretch. It downloads no map data for
this calculation. A missing or invalid block has the same effect as unknown
ground throughout the route.

| Surface            | Rolling resistance on a bike | Speed on foot before the ascent limit |
| ------------------ | ---------------------------: | ------------------------------------: |
| Asphalt or unknown |                          × 1 |                                   × 1 |
| Compacted          |                        × 1.3 |                                   × 1 |
| Gravel             |                        × 1.7 |                                × 0.95 |
| Cobbles and paving |                        × 1.8 |                                   × 1 |
| Dirt               |                        × 2.5 |                                × 0.90 |

For example, a flat kilometre at 10 km/h takes 6 minutes on firm ground. On dirt
the speed falls to 9 km/h, giving 6 minutes 40 seconds without fatigue or a
speed correction. Choosing a gravel bike changes the bike parameters
independently of the surface.

With the same sport, settings and matches, the Mac and Companion calculations
use the same assumptions. For the routes of the
[shared GPX fixtures](../Fixtures/README.md), the difference between the two
calculations must be less than 0.01 seconds for times and margins. The
[parity check](../Companion/README.md#gpx-parity) compares them. This tolerance
measures agreement between implementations. Wind, ground conditions and actual
effort can make both estimates wrong.

## Manual correction during a ride

A rider arriving ten minutes behind plan at a waypoint has already lost those
ten minutes. The forecast accounts for the delay by counting from the current
time and position. Whether the delay will grow depends on its cause. Companion
[stops observing positions](companion-gps.md#location-readings) while the page
is hidden. The resulting gap between readings could mean a single long stop or a
slower pace over the whole leg. This is why the forecast never adjusts the
moving average automatically.

The moving average from a bike computer can account for persistent differences
between the plan and the ride, such as a headwind or rough ground. It is
representative when the distance already covered has a similar mix of climbs,
descents and conditions to the ride as a whole. A slow first climb alone is a
poor basis for a correction. The model already allows for that climb. An average
that includes stops would count their effect again when the forecast adds
[planned breaks](companion-timing.md).

A manual average scales the remaining moving times by the same ratio. The
reference is always the original average for the whole route, including after an
earlier correction.

```text
factor = original moving average / selected moving average
remaining moving time = original time for the remaining stretches × factor
```

For an original average of 24 km/h and a correction to 20 km/h, the factor is
1.2. With no regular pauses and one stop before the finish, the forecast changes
as follows.

| Remaining part     | Original   | Corrected  |
| ------------------ | ---------- | ---------- |
| Level stretch      | 20 min     | 24 min     |
| Climb              | 30 min     | 36 min     |
| Planned stop       | 10 min     | 10 min     |
| **Time to finish** | **60 min** | **70 min** |

The climb still takes 1.5 times as long as the level stretch. A single
correction cannot assign a different resistance to a particular gravel road. The
GPX `offset` adds a fixed amount to each speed, whereas a manual average
multiplies times. Confirming the original average rounded to 0.1 km/h preserves
the unrounded plan. Other corrections use the unrounded average in the ratio.

## Files without an estimate

A plain GPX track can have accurate heights and still give no indication of the
rider's power, system weight or bike type. Cycling requires all three. Without a
recognised sport, Companion assumes cycling. All models require a positive route
length, at least two valid elevations and an average between 0.1 and 99.9 km/h.
Cycling and hiking round the average to tenths before this check. Running keeps
the unrounded average, so the range corresponds to paces from 0:36 to 600:00
min/km.

Without an estimate the distance remains available. A manual moving average
supplies the missing relation between distance and time. The suggested values
are 25 km/h for cycling, 4.5 km/h for hiking and 6:00 min/km for running. There
is no forecast until the user confirms a value.

```text
moving time in hours = remaining distance in km / selected speed in km/h
```

At 20 km/h, 15 km take 45 minutes regardless of gradient. Waypoint stops still
count separately. The hourly pause allowance applies only when a model supplies
the moving time.

## Recalculation

For a ride with an estimate, Companion builds a table of cumulative moving times
once per session. For two positions it interpolates the time at each distance
and subtracts the earlier value. Position changes, clock ticks and adjustments
to the forecast reuse that table.

## Code reference

In `Companion/src/lib/`, `cycling.ts` and `foot.ts` calculate speeds.
`estimate.ts` builds the original average and cumulative times. `forecast.ts`
combines moving time, pauses and stops. The corresponding Mac calculations are
in `RideModel.swift` and `TimeEstimate.swift`.
