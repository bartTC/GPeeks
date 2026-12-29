---
summary: >-
  How GPeeks estimates moving time for cycling, hiking and running, and where
  the estimate can be wrong.
---

# Time estimate

The time estimate is the time an athlete is expected to be **in motion** along a
route: riding, walking or running. Breaks and planned stops are added separately
to work out the arrival times.

The sport of the route decides which settings count. Cycling uses power, weight
and bike type; hiking and running use the speed on flat ground and the maximum
ascent per hour.

The result is a planning estimate. The models have not been checked against
recorded rides, walks or runs. Wind, technical terrain and other conditions can
make the actual time differ. [Saved surface matches](surface.md) apply from the
first estimate. Without them, the estimate can change when local matches become
available. Unknown ground counts as asphalt on a bike and as firm ground on
foot. Firm ground is asphalt, compacted ground and cobbles & paving; gravel and
dirt are slower on foot.

## Settings of the estimate

### Cycling

- **Power, weight and bike type** determine the speed the model expects on each
  gradient. Power is in watts, 150 W at first. Weight, the mass in the formula
  below, is that of rider, bike and luggage: 90 kg at first. The bike type is
  one of four kinds, each with its own drag area and rolling resistance; a
  gravel bike at first.
- **Fatigue** reduces the available power as riding time passes: by 1 % of the
  starting power per hour ridden at first, and to 60 % of it at most.
- **Maximum speed** limits downhill speed, 45 km/h at first; on descents steeper
  than 8 % the bike runs at 70 % of it.
- **Offset** adds a correction in km/h to the speed on every stretch, 0 km/h at
  first. It belongs to the route and is not taken over from another file.

### Hiking and running

- **Speed on the flat** is the starting speed. For hiking it is set in km/h, for
  running as a pace, in minutes and seconds per kilometre or mile.
- **Maximum ascent per hour** limits how quickly height is gained uphill. It is
  a ceiling, not the average ascent rate of the whole route: gentle sections can
  keep the average below it.
- **Fatigue** reduces both speed and maximum ascent per hour over time.
- **Offset** adds a correction in km/h to the speed on every stretch.

What a route on foot starts from until the user sets something, and then from
what was last set for that sport in any file, except the offset, which starts at
0 km/h in every file:

| Setting                       | Hiking                                         | Running                        |
| ----------------------------- | ---------------------------------------------- | ------------------------------ |
| Speed on the flat             | 4.5 km/h                                       | 10 km/h, a pace of 6:00 min/km |
| Maximum ascent per hour       | 300 m                                          | 600 m                          |
| Stopped time per hour         | 0 min                                          | 0 min                          |
| Speed lost per hour (fatigue) | 1 %                                            | 1 %                            |
| Offset                        | 0 km/h, and never taken over from another file | the same                       |

## From moving time to arrival time

For every sport, **Stopped time per hour** adds an allowance for unplanned
pauses. **Planned stops** belong to waypoints, such as a meal or a sleep. With a
start time, GPeeks adds these to the moving time to get the arrival time.

For example, 4 hours in motion, 10 minutes of stopped time per hour and a
30-minute planned stop before the finish give:

```text
4:00 + 0:40 + 0:30 = 5:10 elapsed
```

Starting at 08:00 gives an estimated arrival at 13:10. A planned stop affects
times after its waypoint; arrival at that waypoint is before the stop.

See [Times of day, daylight and stages](times-and-daylight.md) for the full
calculation, cut-offs, time zones and night-time travel.

## How moving time is calculated

GPeeks divides the track into stretches of about 100 m, estimates a speed for
each and adds up the time needed to cover them. Gradient, fatigue and known
surface affect those speeds. The sport also changes the climb thresholds and
gradient colours; see [Distance, ascent and climbs](distance-and-climbs.md).

### Cycling: power, gradient and resistance

The track is cut into stretches of about 100 m. On each stretch the speed is the
one at which the rider's power balances gravity, rolling resistance and air
drag:

```text
power · drivetrain = ½ · air density · drag area · v³ + mass · g · (slope + rolling resistance) / √(1 + slope²) · v
```

- **Power** is what the file's settings say, less what fatigue takes: a per cent
  of it per hour ridden, down to a floor.
- **Rolling resistance** is that of the bike's tyres on asphalt, times a factor
  for the surface of the stretch.
- **Downhill** the speed is at most the fastest speed of the settings, and less
  on steep descents.
- **Offset**: the rider's own correction in km/h is added last, on every
  stretch.
- The model gives riding time only. The stopped time per hour of riding and
  planned stops at waypoints are added to it afterwards (see
  [Times of day, daylight and stages](times-and-daylight.md)).

There is no wind, no drafting, no altitude, and no time lost in corners or at
crossings.

### Hiking and running: gradient and ascent limit

Both sports use the same gradient rule, scaled to the speed on flat ground.
Gentle downhill is faster than flat ground; steeper slopes are slower in either
direction. Uphill, the maximum ascent per hour can lower the speed further.

For example, with a maximum ascent of 300 m per hour, a 20 % uphill stretch
allows at most 1.5 km/h before fatigue and offset. The rule below first
calculates a speed from the gradient, then applies the ascent limit.

The gradient rule alone, at 5 km/h on the flat, before the ascent limit,
fatigue, surface and offset:

| Gradient | Factor | Speed    |
| -------- | ------ | -------- |
| +30 %    | 0.35   | 1.8 km/h |
| +20 %    | 0.50   | 2.5 km/h |
| +10 %    | 0.70   | 3.5 km/h |
| +5 %     | 0.84   | 4.2 km/h |
| 0 %      | 1.00   | 5.0 km/h |
| −5 %     | 1.19   | 6.0 km/h |
| −10 %    | 1.00   | 5.0 km/h |
| −20 %    | 0.70   | 3.5 km/h |
| −30 %    | 0.50   | 2.5 km/h |

```text
v = speed on the flat · fatigue · e^(−3.5 · |slope + 0.05|) / e^(−3.5 · 0.05) · surface factor
uphill: v = min(v, maximum ascent per hour / 1000 · fatigue / slope)
v = v + offset
```

Here v is in km/h, the maximum ascent per hour in metres, fatigue the share that
is left (1 at the start), and slope the gradient as rise over run, so that 20 %
is 0.20. Dividing the ascent by 1000 turns it into km/h.

- **The gradient rule** is the shape of Tobler's hiking function (Waldo Tobler,
  1993: 6 · e^(−3.5 · |slope + 0.05|) km/h, slope as rise over run). Its own 5
  km/h on the flat is replaced by the user's speed; the division makes the
  factor 1 on the flat. Walking is fastest at 5 % downhill and slower the
  further the gradient is from that, up or down.
- **Maximum ascent per hour** is the second number the user sets: the most
  height gained in an hour, in metres. It is a limit, not an average: where the
  gradient is gentle the speed of walking decides, and less height is gained.
  Uphill a stretch is walked no faster than that allows, so at 300 m an hour a
  stretch at 20 % is walked at 1.5 km/h at most. The curve alone climbs too fast
  on steep ground: at 25 % it leaves 42 % of the speed, which at 4.5 km/h on the
  flat are 470 m of height an hour. Downhill there is no such limit. At 4.5 km/h
  on the flat the curve stays under the 500 m an hour that the rule of DIN 33466
  for signposts allows for going down, up to a gradient of about 12 %. Steeper
  than that, the descent is faster than 500 m an hour.
- **Fatigue** takes a per cent of the speed per hour on the way, down to a
  floor, and the same share of the maximum ascent per hour. On a bike it is the
  power that fades, here the speed itself.
- **Offset**: the user's own correction in km/h, added last on every stretch.
- Nobody is slower than `slowest`, whatever the gradient.
- There is no weight, no pack, no altitude and no difference between a path and
  a scramble: a steep stretch is slow by its gradient alone.

## How reliable is the estimate?

On a bike the model leaves out wind, drafting, altitude, corners and crossings.
On foot it leaves out weight, packs and technical difficulty such as scrambling.
Surface comes from OpenStreetMap and can be assigned to the wrong nearby way;
see [Surface](surface.md).

The factors and default settings are assumptions, rather than measurements of a
particular athlete. The following comparisons show the effect of the model; they
are not validation against recorded activity.

### Hiking example: the ascent limit on the Zugspitze

The fixture `Fixtures/files/settings-hiking.gpx` is a route on foot: 10 km with
400 m up and 150 m down, at 4.5 km/h on the flat and 350 m an hour, with 1.5 %
fatigue per hour and an offset of −0.2 km/h: 2:40 h of walking, before the
breaks. Its steepest stretch has 8 %, below the 12 % from which the limit holds
at these settings.

What the limit does on a real route, the way up the Zugspitze through the
Reintal (21.9 km, 2427 m up, routed with BRouter; 4 km/h on the flat, 1 %
fatigue, without the surface):

| Maximum ascent per hour | Walking time |
| ----------------------- | ------------ |
| no limit                | 8:59 h       |
| 400 m                   | 9:05 h       |
| 300 m                   | 10:05 h      |

Over the whole way that is 2427 m in 10:05 h, about 240 m an hour: the average
stays below the limit.

The Alpenverein München & Oberland gives 8 to 10 hours for this way, and the
rule of DIN 33466 gives 11:16 h on the same file, with its 220 m of descent.
Without the limit the two steep parts above the Reintalangerhütte came out at
about 400 m an hour, where the times usually given for them are nearer 250
to 300.

## Reference: formulas, factors and implementation

### Hiking and running constants

| Constant       | Value    | What it is                                                      |
| -------------- | -------- | --------------------------------------------------------------- |
| `steepness`    | 3.5      | how fast the speed falls with the gradient: Tobler's own figure |
| `easiest`      | −0.05    | the slope walked fastest, 5 % downhill: Tobler's own figure     |
| `fatigueFloor` | 0.6      | the speed does not fade below this share of the start           |
| `slowest`      | 0.25 m/s | 0.9 km/h                                                        |

### Bike constants and types

None of these is a measured or an official value. They are common figures for a
rider on that kind of bike; for the surfaces they are estimates of this app.

| Constant            | Value     | What it is                                        |
| ------------------- | --------- | ------------------------------------------------- |
| `gravity`           | 9.81 m/s² |                                                   |
| `airDensity`        | 1.2 kg/m³ | air at about 20 °C near sea level                 |
| `drivetrain`        | 0.97      | share of the power that reaches the wheel         |
| `fatigueFloor`      | 0.6       | power does not fade below this share of the start |
| `steepDescent`      | −8 %      | beyond this gradient the rider brakes harder      |
| `steepDescentSpeed` | 0.7       | share of the fastest speed that is left there     |
| `slowest`           | 1 m/s     | 3.6 km/h, pushing the bike                        |
| `fastest`           | 40 m/s    | upper end of where the speed is looked for        |

| Bike                       | Drag area (m²) | Rolling resistance on asphalt |
| -------------------------- | -------------- | ----------------------------- |
| Road bike                  | 0.32           | 0.005                         |
| Gravel bike                | 0.38           | 0.007                         |
| Touring bike / bikepacking | 0.50           | 0.008                         |
| Mountain bike              | 0.48           | 0.012                         |

### Surface factors for cycling

Where GPeeks knows the surface of a stretch (from OpenStreetMap, see
[Surface](surface.md)), the rolling resistance of the bike is multiplied by a
factor:

| Surface          | Factor |
| ---------------- | ------ |
| Asphalt          | 1.0    |
| Compacted        | 1.3    |
| Gravel           | 1.7    |
| Cobbles & paving | 1.8    |
| Dirt             | 2.5    |
| Unknown          | 1.0    |

- There are no official values for this, and no standard. Published figures are
  single field tests and tyre tests on drums, and they vary widely with tyre,
  pressure and the state of the path. The factors are chosen to lie within the
  ranges usually quoted (asphalt about 0.004–0.006, firm gravel about
  0.006–0.010, rough gravel and dirt 0.010–0.020 and more). Those ranges are
  from memory, not looked up in a source, and the factors are not checked
  against a ride.
- Only the rolling resistance changes. That a rider also descends more slowly on
  loose ground is not in the model.
- A stretch without a known surface uses the asphalt value. When a file contains
  no usable matches, a later local match can increase the riding time.
- The surface of a stretch comes from OpenStreetMap, as [Surface](surface.md)
  describes. A wrong surface there gives a wrong time here.

What the factors do to the moving time, with each file's own settings
(`GPeeks --stats file.gpx`), without and with the surface. The table names the
largest shares of each track:

| Track                   | Surface                              | Without | With    |
| ----------------------- | ------------------------------------ | ------- | ------- |
| Unbound Gravel XL 2026  | 81 % gravel, 17 % asphalt            | 50:54 h | 58:14 h |
| Unbound Gravel 200 2026 | 81 % gravel, 15 % asphalt            | 16:59 h | 18:46 h |
| Mountain Quest 2026     | 41 % gravel, 41 % asphalt, 14 % dirt | 15:32 h | 16:12 h |
| MSR                     | 99 % asphalt                         | 15:06 h | 15:08 h |

### Surface factors on foot and their assumptions

The surface, where it is known, takes a share of the speed:

| Surface                              | Factor |
| ------------------------------------ | ------ |
| Asphalt, compacted, cobbles & paving | 1.0    |
| Gravel                               | 0.95   |
| Dirt                                 | 0.9    |
| Unknown                              | 1.0    |

- Tobler's function is fitted to walking, from figures for marches on paths. For
  running it is used here for want of a better rule of the same simplicity: a
  runner loses less on gentle gradients and walks the steep ones, which the one
  curve does not tell apart.

- The two surface factors are estimates of this app, checked against nothing.
  The classes are those made for a bike ([Surface](surface.md)): they say what a
  way is made of, not how hard it is to walk. What makes a path slow on foot
  (roots, scree, steps) is rather in OpenStreetMap's `sac_scale` and
  `trail_visibility`, which GPeeks does not read.

- Tobler's own factor for leaving the path, 0.6, is not used: a GPX route is
  taken to follow a way.

- The 300 m an hour for hiking are the figure of DIN 33466, the rule behind the
  times on signposts (4 km/h, 300 m up and 500 m down in an hour). The 600 m for
  running are an estimate of this app.

- With a speed on the flat of 4 km/h and 300 m an hour the limit holds from a
  gradient of about 11 %, and at 4.5 km/h from about 9 %.

### Input limits and storage

The settings have these limits:

- The speed on the flat is at least 0.1 km/h in a file; a speed of 0 is read as
  the one the sport starts from.
- A pace is typed as minutes and seconds ("5:30") or as minutes alone ("6",
  "5,5"). It is at least 1:00. It is kept as km/h rounded to a thousandth (5:30
  min/km is 10.909 km/h), which gives the same pace back to the second.
- The maximum ascent per hour is at least 1 m in a file; 0 is read as the one
  the sport starts from. It is rounded to the ten where it is shown, in metres
  or feet.
- Breaks and fatigue are 0 or more. The offset is −30 km/h or more.

### Code and maintenance

All the numbers are in one file, `Sources/GPeeks/RideModel.swift`: `RideModel`
for the bike, `FootModel` for hiking and running. The model itself is
`TimeEstimate` in `Sources/GPeeks/TimeEstimate.swift`.
`Contrib/Skills/gpeeks/set_settings.py` and Companion implement both models,
including the saved surface factors. Changes to the constants in
`RideModel.swift` also apply to both implementations and this document.

The time in motion is called moving time in the code (`movingTime`) and in what
an assistant is answered (`moving_s`) whatever the sport. The interface says
riding time, walking time or running time.

A file that names no sport is a route for a bike. The speed on flat ground is
stored in km/h for both hiking and running (`flatspeed`); the route sport is
stored as `sport`.

### Model checks and open questions

- On foot nothing is checked against a recorded walk or run: neither the
  gradient rule for running, nor the surface factors, nor the speeds and the
  maximum ascent per hour a file starts from. The one comparison is the
  Zugspitze above, against times that are published.
- Kayaking is not modelled. A speed on the water alone would be easy, but what
  decides the time of a tour by kayak is where the boat is carried and where it
  is paddled, and the current; none of that is in a GPX file, and GPeeks has no
  way to mark it. On water there is also no gradient and no surface, so climbs
  and gradient colours mean nothing there.
- The factors are not checked against recorded tracks. A track with time stamps
  and a known power would show whether the estimate with the surface is nearer
  to the time taken than the one without.
- Whether the rolling resistance of the mountain bike, 0.012, already assumes
  rough ground; then the surface factor counts it twice.
