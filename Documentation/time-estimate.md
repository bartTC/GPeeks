# Time estimate

How GPeeks works out riding times, which numbers it assumes, and how sure they are.

All the numbers are in one file, `Sources/GPeeks/RideModel.swift`. The model itself is `TimeEstimate` in `Sources/GPeeks/TimeEstimate.swift`. `Contrib/Skills/gpeeks-waypoints/set_settings.py` has the model once more, without the surface; a number changed in `RideModel.swift` is to be changed there and in this document too.

## The model

The track is cut into stretches of about 100 m. On each stretch the speed is the one at which the rider's power balances gravity, rolling resistance and air drag:

```text
power · drivetrain = ½ · air density · drag area · v³ + mass · g · (slope + rolling resistance) / √(1 + slope²) · v
```

- **Power** is what the file's settings say, less what fatigue takes: a per cent of it per hour ridden, down to a floor.
- **Rolling resistance** is that of the bike's tyres on asphalt, times a factor for the surface of the stretch.
- **Downhill** the speed is at most the fastest speed of the settings, and less on steep descents.
- **Offset**: the rider's own correction in km/h is added last, on every stretch.
- Breaks per hour of riding and planned stops at waypoints are added to the riding time; they are not part of this model (see `times-and-daylight.md`).

There is no wind, no drafting, no altitude, and no time lost in corners or at crossings.

## The numbers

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

## Surface

Where GPeeks knows the surface of a stretch (from OpenStreetMap, see `surface.md`), the rolling resistance of the bike is multiplied by a factor:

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

## Open

- The factors are not checked against recorded rides. A ride with time stamps and a known power would show whether the estimate with the surface is nearer to the time ridden than the one without.
- Whether the rolling resistance of the mountain bike, 0.012, already assumes rough ground; then the factor counts it twice.
