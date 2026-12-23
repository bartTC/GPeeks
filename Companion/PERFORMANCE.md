# Companion performance

The [timeline](README.md#timeline) recalculates on GPS fixes, clock ticks and
user actions. During a glide the browser animates the rows between updates. In
[measurements on the iPhone simulator](#time-per-gps-fix), updating the timeline
took the most time in all nine scenarios.

## When the timeline recalculates

The timeline updates on events. Even while the rider stands still, the phone can
send GPS fixes and the clock can move the arrival times forward.

- **Open, restore or reset a ride.** Each new `RideSession` builds the plan and,
  when the GPX supports it, a table of cumulative cycling times. Later forecasts
  look up and interpolate those times for the remaining route.
- **GPS fix.** The browser sets the pace of `watchPosition()`. For each usable
  fix, `RidePosition` checks every track edge within each segment to locate the
  rider and update the next waypoint. On approach to a planned stop it also
  forecasts the departure, so a single fix can trigger two forecasts when the
  timeline is open. The timeline also refreshes on GPS errors and when the last
  fix goes stale after 30 seconds.
- **Clock.** Every 15 seconds on the phone, the open timeline refreshes if it
  has a route position and the ride is unfinished. It uses the last known
  distance and the current time. The 15-second limit on
  [saving progress](README.md#one-saved-ride) is independent of this timer.
- **Interaction.** Opening the timeline, returning from the map, resizing the
  window or header, and applying a speed or break change refresh the timeline.
  The speed and break editors also calculate previews as the selection changes.
  Scrolling alone updates whether to follow the rider and show **Find me**.

GPS fixes are processed as they arrive. The
[timeline controller](src/state/timeline-controller.ts) combines pending redraws
from GPS, clock and resize events into one `requestAnimationFrame` callback.
Each render gets the plan or live forecast, updates the rows and measures their
positions to place the rider and redraw the daylight gradient. The browser
animates the 420 ms glide between layouts without recalculating the forecast on
each frame.

During automatic [simulator playback](README.md#simulator), the clock and
position keep advancing every 120 ms. If a glide is running, the timeline waits
for it to finish and then draws the latest position. Intermediate fixes still
update the ride. Manual seeks, resizing and device GPS can interrupt a glide
immediately.

The timeline skips rendering while the full-screen map is open or the page is
hidden. Live GPS can continue on the dashboard and map. Hiding the page stops
the watch. On return the timeline refreshes and live GPS requests a fresh fix if
still enabled.

## Time per GPS fix

On 23 December 2026 we measured 1,852 updates of the open timeline at commit
`ed2631d`. **Updating the timeline took the largest share in every scenario.**
At km 66 of the evening ride it took 2.82 ms of the 4.22 ms per fix. With 50
waypoints on the same track it took 4.65 ms. On the 600 km ride the daylight
calculation alone took 2.61 ms.

Times are in milliseconds per fix. The four stages and the total are means. P95
is the time within which 95% of updates completed. The total includes the
remaining work in the location callback, such as updating the ride state.

| Ride | Fixes | GPS | Forecast | Daylight | Timeline | Total | P95 |
| -- | -: | -: | -: | -: | -: | -: | -: |
| Evening, km 3 | 280 | 0.05 | 0.05 | 0.29 | 3.54 | 4.35 | 7 |
| Evening, km 66 | 280 | 0.13 | 0.06 | 0.83 | 2.82 | 4.22 | 8 |
| Evening, km 66 with 50,000 track points | 280 | 1.00 | 0.04 | 1.20 | 3.07 | 5.88 | 9 |
| Evening, km 66 with 50 waypoints | 280 | 0.02 | 0.04 | 0.59 | 4.65 | 5.66 | 10 |
| 200 km, approaching Lunch | 280 | 0.10 | 0.07 | 0.97 | 3.86 | 5.50 | 8 |
| 600 km, km 284 | 280 | 0.26 | 0.03 | 2.61 | 3.64 | 7.39 | 11 |
| Evening, km 66 at 1 Hz | 32 | 0.06 | 0.03 | 0.97 | 3.59 | 5.53 | 8 |
| Stress test, same target | 94 | 0.04 | 0.00 | 0.10 | 9.69 | 9.98 | 11 |
| Stress test, new target | 46 | 0.00 | 0.00 | 0.15 | 12.02 | 12.33 | 14 |

- **GPS** measures matching the fix to the track in
  [`project`](src/lib/position.ts). **Forecast** includes time spent in all
  calls to [`projection`](src/lib/forecast.ts) for that fix. On approach to
  Lunch there were two calls per fix, taking 0.07 ms combined.
- **Daylight** includes preparing the samples, calculating the
  [sun's position](src/lib/daylight.ts) and building the gradient. The evening
  ride averaged 182 samples near the start and 799 at km 66 as the recorded
  trail grew. The long ride averaged 3,391.
- **Timeline** covers the remaining work of the
  [controller](src/state/timeline-controller.ts), including text updates, DOM
  changes, geometry, animation setup and a final read of the track height to
  force pending layout. In the stress test, when the target changed, geometry
  and the layout it triggered took 4.80 ms and preparing animations took another
  3.59 ms.

### Measurement setup and limits

We instrumented a separate release build in Safari 26.4 on the iOS 26.4 iPhone
17 Pro simulator, hosted on an Apple M3 Max. The viewport was 402 × 714 CSS
pixels with animations enabled. We supplied the clock and GPS fixes and disabled
MapKit, update checks and the independent 15-second refresh.

The first six cases ran twice in different orders, each with 16 warm-up fixes
and 140 measured fixes at roughly 120 ms intervals. Each fix advanced the ride
by one second and 6.35 m. We filled in the earlier trail at 102 m intervals. The
1 Hz comparison ran once. The stress test jumped nearly a kilometre per fix on
the 50-waypoint route to force frequent changes of leg during glides.

The [evening ride](../Fixtures/waypoints/evening-ride.gpx) covers 140 km with
1,401 track points and five waypoints. One variant interpolated the track to
50,000 points. Another added 45 waypoints. We also used
[cut-offs and stops](../Fixtures/waypoints/cutoffs-and-stops.gpx) at km 57 and
[the 600 km track](../Fixtures/tracks/long-600km.gpx) with five added waypoints
and the evening ride's cycling settings.

Safari's clock resolved 1 ms. A reading of 0.00 ms can mean the call finished
within one clock tick. To time short functions separately, we repeated the last
input in six batches per run, discarded the first and took the median of the
remaining batch means. Matching the evening ride took 6.5 µs per call, rising to
233 µs with 50,000 points. A forecast at km 66 took 0.7 µs. These isolated
timings show how the work scales and are separate from the table.

Timings varied between runs. At km 66 of the evening ride the timeline alone
averaged 1.94 ms in one run and 3.69 ms in the other. The single 1 Hz run
therefore gives only a rough comparison.

Eight of the 1,852 updates exceeded 16.67 ms, the time available for a whole
frame at 60 fps. The measurements exclude GPX import, opening the timeline,
waiting for the next frame, painting and GPU compositing. The simulator timings
alone cannot establish what causes stutter on an iPhone.

### Where to investigate first

1. Measure whether the timeline can skip geometry reads and animation setup when
   the active leg and row sizes stay the same.
2. On long rides, try reusing daylight calculations for the recorded trail.
   Check that going back in the simulator still discards later samples.
3. Keep the current GPS search and forecast unless measurements on a phone show
   a bottleneck there.

## Smoothness in Safari

The playback multiplier changes how far the rider travels per update. At 60× the
demo advances about 7.2 seconds per 120 ms tick, compared with 1.2 seconds at
10×. This can put arrival and departure within a single 420 ms animation. In the
original demo, every fix cancelled the current animation and started another
ease-out from the visible position.

### Leaving CP2 at 60×

On 23 December 2026 we started the evening ride at km 84.7 in Safari on the iOS
26.4 iPhone 17 Pro simulator (402 × 714 CSS pixels). We logged the highlight's
animation starts, cancellations and completions, scroll positions and animation
frame timestamps, with screen capture off.

- In four runs of the original demo, leaving CP2 for CP3 started 11 highlight
  animations per run. All 11 were cancelled. The last cancellation came about
  1.36 s after the first start.
- Waiting for the glide to finish eliminated the restarts. Two extra 30 px
  corrections remained on the short page. Safari adjusted the scroll position as
  the track changed height and the next update tried to scroll back. Playback
  now keeps a leg in place when it clears the toolbar padding and is within the
  existing 40 px following tolerance.
- With both changes, the departure produced one completed glide in each run. We
  compared two runs per duration, once from the top of the page and once from a
  40 px scroll offset. At 420 ms the longest gap between frame callbacks during
  departure was 48 ms in both runs. At 1 s the gaps were 49 and 56 ms. In all
  four runs the gap straddled the start of the glide.

We kept 420 ms. Extending the animation delayed the next update and left the
initial gap. The cause of that gap still needs investigation on a physical
iPhone. Frame callbacks alone cannot tell us when the screen presented a frame.

### Reading a Safari trace

In a 7.16 s Web Inspector recording of the evening ride leaving CP2, the
highlight's top edge moved from about 243 to 135 CSS pixels over roughly one
second. The 25 animation frame callbacks took at most 8.15 ms each. Four
Composite events lasted 84–94 ms. The recording also included 71 screenshots,
one per Composite event, with a median gap of 94 ms. That sampling interval
cannot establish the display frame rate or separate recording overhead from the
cost of presenting a frame.

- **Restart Safari before judging.** A Safari session that has run for long,
  with many reloads from `just companion sim`, stutters by itself and looks like
  a regression.
- **The tests cannot show it.** Headless WebKit has no GPU compositing. There
  the glide runs at 60 frames a second, and the work per fix, the number of
  elements and the number of animations stay flat over 30 waypoints and after
  eight loaded files. Numbers from the tests are no proof of smoothness in
  Safari.
- **Measure in Web Inspector.** First watch the same change without screen
  sharing or recording. Then record it with the Screenshots timeline off.
  Compare the frame intervals with JavaScript, Layout, Paint and Composite
  events. The [per-fix measurements](#time-per-gps-fix) exclude compositing.
- **Tried and dropped.** Filling the gap in the line while rows glide, keeping a
  glide running through fixes that move no row, sliding the rider by additive
  animations, and gliding only the rows in sight. Chrome stayed smooth, Safari
  did not get smoother.
