# Speed and moving time

The average marked **Ø** is the speed assumed for the whole ride while moving.
It excludes breaks. A new GPS position changes the distance still to ride and
the predicted arrival times. The average stays fixed until a manual correction
replaces it.

## Cycling model

Companion uses the Mac's [cycling model](time-estimate.md) for a route with
unknown surface. It calculates the time for each stretch from the heights and
settings in the [GPX file](companion.md). The settings describe the rider and
bike for this particular ride.

| Input                                  | Effect on moving time                                                                                       |
| -------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Average power (`power`, W)             | Power available at the start. The drivetrain transmits 97% of the available power.                          |
| System weight (`mass`, kg)             | Rider, bike and luggage together. Mass affects both gravity and rolling resistance.                         |
| Bike type (`bike`)                     | Determines aerodynamic drag and rolling resistance. The four types are road, gravel, loaded and mountain.   |
| Elevation (`ele`, m)                   | The change in height divided by the length of the stretch gives its gradient.                               |
| Fatigue (`fatigue`, % per moving hour) | Reduces available power linearly to a minimum of 60% of the initial power. The default loss is 1% per hour. |
| Downhill limit (`maxspeed`, km/h)      | Defaults to 45 km/h. On descents steeper than 8% the limit drops by 30%.                                    |
| Speed correction (`offset`, km/h)      | Added on each stretch after the downhill limit. The default is zero.                                        |

The route is divided into equal stretches of about 100 m, with at least one and
at most 20,000 stretches. Companion interpolates heights at their boundaries and
solves for the speed at which power balances air resistance, rolling resistance
and gravity. The minimum speed after correction is 1 m/s.

Each stretch contributes its length divided by its speed to **moving time**. The
sum gives the time for the whole route. For example, 10 km at 15 km/h take 40
minutes and 10 km at 30 km/h take 20 minutes. The average over the 20 km is 20
km/h. The arithmetic mean of the speeds, 22.5 km/h, gives too little weight to
the slower stretch.

## Surface and the difference from the Mac

The Mac can match the track to [surface data](surface.md) from OpenStreetMap.
Those matches are separate from the GPX file. Companion uses the selected bike's
rolling resistance on asphalt for every stretch. Selecting a gravel bike changes
the bike parameters. It says nothing about which parts of the route are gravel.

With the same cycling settings and no surface data on the Mac, the two
calculations use the same assumptions. For the test routes, the difference
between the two calculations must be less than 0.01 seconds for times and
margins. This tolerance measures agreement between implementations. Wind, ground
conditions and actual effort can make both estimates wrong.

## Manual correction during a ride

A rider arriving ten minutes behind plan at a waypoint has already lost those
ten minutes. The forecast accounts for the delay by counting from the current
time and position. Whether the delay will grow depends on its cause. Companion
stops observing positions while the page is hidden. The same gap between
readings could mean a single long stop or a slower pace over the whole leg. This
is why the forecast never adjusts the moving average automatically.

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

## Files without a cycling estimate

A plain GPX track can have accurate heights and still give no indication of the
rider's power, system weight or bike type. Companion requires all three, a
positive route length and at least two valid elevations. It also checks that the
calculated average rounded to tenths lies between 0.1 and 99.9 km/h.

Without an estimate the distance remains available. A manual moving average
supplies the missing relation between distance and time. The initial preview of
25 km/h has no effect on the ride until confirmed. The same constant-speed
calculation applies to hiking and running in Companion.

```text
moving time in hours = remaining distance in km / selected speed in km/h
```

At 20 km/h, 15 km take 45 minutes regardless of gradient. Waypoint stops still
count separately. The hourly pause allowance belongs to the cycling model.

## Recalculation

For a ride with a cycling estimate, Companion builds a table of cumulative
moving times once per session. For two positions it interpolates the time at
each distance and subtracts the earlier value. Position changes, clock ticks and
adjustments to the forecast reuse that table. The browser
[animates the timeline](companion-performance.md#waypoint-transitions) between
updates without repeating the cycling calculation.

## Code reference

In `Companion/src/lib/`, `cycling.ts` calculates the original average and
cumulative times. `forecast.ts` combines moving time, pauses and stops. The
corresponding Mac calculations are in `RideModel.swift` and
`TimeEstimate.swift`.
