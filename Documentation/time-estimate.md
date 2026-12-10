# Time estimate

How GPeeks works out the time in motion along a route, which numbers it assumes, and how sure they are.

A route has a sport: cycling, hiking or running. It is a setting of the route (the panel Speed on the map, `sport` in the file) and says which model gives the speed on a stretch: the physics of a bike, or a speed on foot. Everything after that is the same for every sport: the breaks, the planned stops, the times of day ([Times of day, daylight and stages](times-and-daylight.md)). Besides the estimate the sport changes what counts as a climb and the scale of the gradient's colours ([Distance, ascent and climbs](distance-and-climbs.md)). A file that names no sport is a route for a bike.

All the numbers are in one file, `Sources/GPeeks/RideModel.swift`: `RideModel` for the bike, `FootModel` for hiking and running. The model itself is `TimeEstimate` in `Sources/GPeeks/TimeEstimate.swift`. `Contrib/Skills/gpeeks-waypoints/set_settings.py` has both models once more, without the surface; a number changed in `RideModel.swift` is to be changed there and in this document too.

The time in motion is called riding time in the code (`ridingTime`) whatever the sport. The interface says riding time, walking time or running time.

## The model for a bike

The track is cut into stretches of about 100 m. On each stretch the speed is the one at which the rider's power balances gravity, rolling resistance and air drag:

```text
power · drivetrain = ½ · air density · drag area · v³ + mass · g · (slope + rolling resistance) / √(1 + slope²) · v
```

- **Power** is what the file's settings say, less what fatigue takes: a per cent of it per hour ridden, down to a floor.
- **Rolling resistance** is that of the bike's tyres on asphalt, times a factor for the surface of the stretch.
- **Downhill** the speed is at most the fastest speed of the settings, and less on steep descents.
- **Offset**: the rider's own correction in km/h is added last, on every stretch.
- Breaks per hour of riding and planned stops at waypoints are added to the riding time; they are not part of this model (see [Times of day, daylight and stages](times-and-daylight.md)).

There is no wind, no drafting, no altitude, and no time lost in corners or at crossings.

## The numbers for a bike

None of these is a measured or an official value. They are common figures for a rider on that kind of bike; for the surfaces they are estimates of this app.

| Constant | Value | What it is |
| --- | --- | --- |
| `gravity` | 9.81 m/s² | |
| `airDensity` | 1.2 kg/m³ | air at about 20 °C near sea level |
| `drivetrain` | 0.97 | share of the power that reaches the wheel |
| `fatigueFloor` | 0.6 | power does not fade below this share of the start |
| `steepDescent` | −8 % | beyond this gradient the rider brakes harder |
| `steepDescentSpeed` | 0.7 | share of the fastest speed that is left there |
| `slowest` | 1 m/s | 3.6 km/h, pushing the bike |
| `fastest` | 40 m/s | upper end of where the speed is looked for |

| Bike | Drag area (m²) | Rolling resistance on asphalt |
| --- | --- | --- |
| Road bike | 0.32 | 0.005 |
| Gravel bike | 0.38 | 0.007 |
| Touring bike / bikepacking | 0.50 | 0.008 |
| Mountain bike | 0.48 | 0.012 |

## Surface on a bike

Where GPeeks knows the surface of a stretch (from OpenStreetMap, see [Surface](surface.md)), the rolling resistance of the bike is multiplied by a factor:

| Surface | Factor |
| --- | --- |
| Asphalt | 1.0 |
| Compacted | 1.3 |
| Gravel | 1.7 |
| Cobbles & paving | 1.8 |
| Dirt | 2.5 |
| Unknown | 1.0 |

- There are no official values for this, and no standard. Published figures are single field tests and tyre tests on drums, and they vary widely with tyre, pressure and the state of the path. The factors here were chosen on 8 December 2026 to lie within the ranges usually quoted (asphalt about 0.004–0.006, firm gravel about 0.006–0.010, rough gravel and dirt 0.010–0.020 and more). Those ranges are from memory, not looked up in a source, and the factors were not checked against a ride.
- Only the rolling resistance changes. That a rider also descends more slowly on loose ground is not in the model.
- A track whose surface is not known, or not yet loaded, is estimated as asphalt throughout. The surface is read after the file is opened, so the times of a track on rough ground change once it is there.
- The surface of a stretch is that of the nearest way in OpenStreetMap that runs the same direction; where a way has no `surface` tag it is guessed from the kind of road. Wrong there, it is wrong here.

What the factors do to the riding time, with each file's own settings (`GPeeks --stats file.gpx`, 8 December 2026):

| Track | Surface | Without | With |
| --- | --- | --- | --- |
| Unbound Gravel XL 2026 | 81 % gravel, 17 % asphalt | 50:54 h | 58:14 h |
| Unbound Gravel 200 2026 | 81 % gravel, 15 % asphalt | 16:59 h | 18:46 h |
| Mountain Quest 2026 | 41 % gravel, 41 % asphalt, 14 % dirt | 15:32 h | 16:12 h |
| MSR | 99 % asphalt | 15:06 h | 15:08 h |

## On foot: hiking and running

Hiking and running share one model and differ in the speed they start from and in how it is said. The one number the user sets is the **speed on flat, firm ground**: a hiker in km/h, a runner as a pace, the minutes and seconds a kilometre (or a mile) takes. It is kept in km/h for both (`flatspeed`). The model says what is left of it on a gradient:

```text
v = speed on the flat · fatigue · e^(−3.5 · |slope + 0.05|) / e^(−3.5 · 0.05) · surface factor
uphill: v = min(v, maximum ascent per hour · fatigue / slope)
v = v + offset
```

- **The gradient rule** is the shape of Tobler's hiking function (Waldo Tobler, 1993: 6 · e^(−3.5 · |slope + 0.05|) km/h, slope as rise over run). Its own 5 km/h on the flat is replaced by the user's speed; the division makes the factor 1 on the flat. Walking is fastest at 5 % downhill and slower the further the gradient is from that, up or down.
- **Maximum ascent per hour** is the second number the user sets: the most height gained in an hour, in metres. It is a limit, not an average: where the gradient is gentle the speed of walking decides, and less height is gained. Uphill a stretch is walked no faster than that allows, so at 300 m an hour a stretch at 20 % is walked at 1.5 km/h at most. The curve alone climbs too fast on steep ground: at 25 % it leaves 42 % of the speed, which at 4.5 km/h on the flat are 470 m of height an hour. Downhill there is no such limit: the curve stays under the 500 m an hour that the rule of signposts has for going down.
- **Fatigue** takes a per cent of the speed per hour on the way, down to a floor, and the same share of the maximum ascent per hour. On a bike it is the power that fades, here the speed itself.
- **Offset**: the user's own correction in km/h, added last on every stretch.
- Nobody is slower than `slowest`, whatever the gradient.
- There is no weight, no pack, no altitude and no difference between a path and a scramble: a steep stretch is slow by its gradient alone.

What the factor makes of 5 km/h on the flat:

| Gradient | Factor | Speed |
| --- | --- | --- |
| +30 % | 0.35 | 1.8 km/h |
| +20 % | 0.50 | 2.5 km/h |
| +10 % | 0.70 | 3.5 km/h |
| +5 % | 0.84 | 4.2 km/h |
| 0 % | 1.00 | 5.0 km/h |
| −5 % | 1.19 | 6.0 km/h |
| −10 % | 1.00 | 5.0 km/h |
| −20 % | 0.70 | 3.5 km/h |
| −30 % | 0.50 | 2.5 km/h |

| Constant | Value | What it is |
| --- | --- | --- |
| `steepness` | 3.5 | how fast the speed falls with the gradient: Tobler's own figure |
| `easiest` | −0.05 | the slope walked fastest, 5 % downhill: Tobler's own figure |
| `fatigueFloor` | 0.6 | the speed does not fade below this share of the start |
| `slowest` | 0.25 m/s | 0.9 km/h |

What a route on foot starts from until the user sets something, and then from what was last set for that sport in any file:

| Setting | Hiking | Running |
| --- | --- | --- |
| Speed on the flat | 4.5 km/h | 10 km/h, a pace of 6:00 min/km |
| Maximum ascent per hour | 300 m | 600 m |
| Breaks per hour | 0 min | 0 min |
| Speed lost per hour (fatigue) | 1 % | 1 % |
| Offset | 0 km/h, and never taken over from another file | the same |

What the panel takes:

- The speed on the flat is at least 0.1 km/h in a file; a speed of 0 is read as the one the sport starts from.
- A pace is typed as minutes and seconds ("5:30") or as minutes alone ("6", "5,5"). It is at least 1:00, and the arrow keys change it by 5 seconds. It is kept as km/h rounded to a thousandth (5:30 min/km is 10.909 km/h), which gives the same pace back to the second.
- The maximum ascent per hour is at least 1 m in a file; 0 is read as the one the sport starts from. The panel shows it to the ten, in metres or feet, and the arrow keys change it by 50.
- Breaks and fatigue are 0 or more. The offset is −30 km/h or more.

The surface, where it is known, takes a share of the speed:

| Surface | Factor |
| --- | --- |
| Asphalt, compacted, cobbles & paving | 1.0 |
| Gravel | 0.95 |
| Dirt | 0.9 |
| Unknown | 1.0 |

- Tobler's function is fitted to walking, from figures for marches on paths. For running it is used here for want of a better rule of the same simplicity: a runner loses less on gentle gradients and walks the steep ones, which the one curve does not tell apart.
- The two surface factors are estimates of this app, chosen on 9 December 2026 and checked against nothing. The classes are those made for a bike ([Surface](surface.md)): they say what a way is made of, not how hard it is to walk. What makes a path slow on foot (roots, scree, steps) is rather in OpenStreetMap's `sac_scale` and `trail_visibility`, which GPeeks does not read.
- Tobler's own factor for leaving the path, 0.6, is not used: a GPX route is taken to follow a way.

- The 300 m an hour for hiking are the figure of DIN 33466, the rule behind the times on signposts (4 km/h, 300 m up and 500 m down in an hour). The 600 m for running are an estimate of this app.
- With a speed on the flat of 4 km/h and 300 m an hour the limit holds from a gradient of about 12 %.

The fixture `Fixtures/files/settings-hiking.gpx` is a route on foot: 10 km with 400 m up and 150 m down, at 4.5 km/h on the flat and 350 m an hour, 2:40 h of walking; its 8 % do not reach the limit.

What the limit does on a real route, the way up the Zugspitze through the Reintal (21.9 km, 2427 m up, routed with BRouter on 9 December 2026; 4 km/h on the flat, 1 % fatigue, without the surface):

| Maximum ascent per hour | Walking time |
| --- | --- |
| no limit | 8:59 h |
| 400 m | 9:05 h |
| 300 m | 10:05 h |

Over the whole way that is 2427 m in 10:05 h, about 240 m an hour: the average stays below the limit.

The Alpenverein München & Oberland gives 8 to 10 hours for this way, and the rule of DIN 33466 gives 10:45 h on the same file. Without the limit the two steep parts above the Reintalangerhütte came out at about 400 m an hour, where the times usually given for them are nearer 250 to 300.

## Open

- On foot nothing is checked against a recorded walk or run: neither the gradient rule for running, nor the surface factors, nor the speeds and the maximum ascent per hour a file starts from. The one comparison is the Zugspitze above, against times that are published.
- Kayaking, the third sport of the plan, was dropped. A speed on the water alone would be easy, but what decides the time of a tour by kayak is where the boat is carried and where it is paddled, and the current; none of that is in a GPX file, and GPeeks has no way to mark it. On water there is also no gradient and no surface, so climbs and gradient colours mean nothing there.
- The factors are not checked against recorded rides. A ride with time stamps and a known power would show whether the estimate with the surface is nearer to the time ridden than the one without.
- Whether the rolling resistance of the mountain bike, 0.012, already assumes rough ground; then the factor counts it twice.
