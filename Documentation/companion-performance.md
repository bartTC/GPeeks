---
summary: >-
  How the Companion timeline stays up to date during a ride, and how long an
  update took in the iPhone simulator.
---

# Rendering and performance

The visible timeline updates its [arrival times](companion-timing.md) with each
new GPS position and every 15 seconds while the ride is in progress. When the
next waypoint changes, the browser moves the highlight from one leg to the next
over 420 milliseconds. Drawing the frames in between requires no further
forecast. A leg is the part of the track between two consecutive visible
waypoints, with the start and the finish as the outer ends. Hidden and off-track
waypoints end no leg.

## What triggers an update

The browser supplies position readings at its own rate. Companion processes each
usable reading as it arrives. The timeline collects pending changes for the next
frame, so two readings before that frame can advance the ride twice and produce
a single redraw.

**Trigger**

: **Work on the visible timeline**

Opening the timeline or returning from the map

: Lay out the forecast from the current position, or the plan if there is no
position yet.

New position

: Match the rider to the track, update the active leg and forecast the remaining
ride.

GPS error or 30 seconds without a fresh reading

: Update the location status.

Clock tick

: Every 15 seconds, refresh the forecast from the last known position while the
ride is unfinished.

Change of speed or planned break

: Preview the revised times. Applying the change updates the timeline.

Change of window or header size

: Measure the new layout and reposition the rider and daylight bands.

Scrolling

: Check whether the timeline still follows the rider. It follows until the user
scrolls away from the rider's position. Scrolling alone leaves the forecast
unchanged.

For a planned departure at 15:05, each tick during the stop reduces the
remaining wait. The predicted finish stays the same until 15:05. At 15:10, if
the rider is still there, the predicted finish is five minutes later. The
[timer for saving progress](companion-data.md#data-on-the-device) runs
independently.

The dashboard and full-screen map can keep receiving positions without rendering
the timeline. Hiding the entire page stops the location watch. On return,
Companion requests a fresh position if live location is enabled and the ride is
unfinished.

## From a position to a frame

For a ride with a [time estimate](companion-speed.md), Companion calculates the
moving time on each stretch once per session and stores the running total. If
the total is 3 h 10 min at the rider's position and 4 h 25 min at the next
checkpoint, the remaining moving time is 1 h 15 min. Companion interpolates
within a stretch. The same two lookups and subtraction give the moving time
however many hills lie between the two positions.

Each update of the open timeline involves four main tasks.

1. **Track matching.** Companion projects the [GPS position](companion-gps.md)
   onto the lines between track points. A more densely recorded track gives it
   more lines to check, even when the route length stays the same.
2. **Forecast.** Companion combines moving times with the current wait and stops
   ahead. On approach to a planned stop, it also keeps an estimate of departure.
   One position can therefore trigger two forecasts, one for the
   [estimate of departure](companion-timing.md#changing-a-planned-break) and one
   for the arrival times on the timeline.
3. **Daylight.** The times already observed and those forecast ahead determine
   where the [light changes](companion-timing.md#daylight-along-the-route). The
   calculation places those changes along the track, including any time spent
   stationary. It works on samples, each a distance along the track with a time:
   every position reading, arrival and departure, and with a time estimate every
   whole kilometre between two of them.
4. **Layout.** Companion updates the waypoint rows and measures their positions
   after the text has wrapped. It uses the resulting distances on screen to
   place the rider, the highlight and the daylight bands. A waypoint with a
   two-line name takes more space than one with a short name.

## Waypoint transitions

When a different leg becomes active, the old leg contracts and the new one
expands. Companion measures the visible positions before and after the change.
For example, a row that ends up 80 pixels higher starts the animation 80 pixels
below its new position. The browser reduces that offset to zero over 420 ms. The
two edges of the highlight move independently so it can change height as it
travels.

A live position can interrupt the transition. The next movement starts from the
rows' current positions on screen. With reduced motion enabled or after a change
in screen size, Companion places the rows directly in their new positions.

Automatic playback in the Companion simulator, which replays a ride with
simulated time and positions, supplies a position every 120 ms. Three more
positions can arrive during one transition. To let the movement finish,
Companion advances the ride on each reading and redraws the timeline with the
latest position at the end of the transition. A manual jump takes effect
immediately.

## Measured time per position

The figures in this section come from the iPhone simulator on a Mac. They cannot
establish the frame rate on a phone.

On a 140 km route with five waypoints and 1,401 track points, an update averaged
**4.29 ms** in the iPhone simulator. Updating the rows and their layout took
2.95 ms of that time. With 50 waypoints on the same track, layout took 4.58 ms.
Increasing the number of track points to 50,000 while keeping the original five
waypoints raised the time to match a position from 0.07 to 0.98 ms.

The 140 km route is `Fixtures/waypoints/evening-ride.gpx`. For 50,000 track
points its track was interpolated, and for 50 waypoints 45 were added. The 200
km route is `Fixtures/waypoints/cutoffs-and-stops.gpx`. The 600 km route is
`Fixtures/tracks/long-600km.gpx` with five added waypoints and the cycling
settings of the 140 km route.

Times are in milliseconds per GPS reading. The four stages and the total are
means over 280 readings. The total includes other work such as updating the ride
state. P95 is the time within which 95% of the updates finished.

| Route and position             | Match | Forecast | Daylight | Layout | Total | P95 |
| ------------------------------ | ----: | -------: | -------: | -----: | ----: | --: |
| 140 km, at km 66               |  0.07 |     0.04 |     0.80 |   2.95 |  4.29 |   7 |
| 140 km, 50,000 track points    |  0.98 |     0.02 |     1.25 |   3.38 |  6.09 |   9 |
| 140 km, 50 waypoints           |  0.04 |     0.05 |     0.55 |   4.58 |  5.51 |   9 |
| 200 km, at km 57 before a stop |  0.07 |     0.14 |     0.98 |   3.38 |  4.94 |   8 |
| 600 km, at km 284              |  0.24 |     0.03 |     2.70 |   3.55 |  7.32 |  11 |

All three 140 km runs started near km 66. On the 200 km route, the 0.14 ms
covers both forecasts on approach to the stop. On the 600 km ride the daylight
calculation used an average of 3,391 samples per update, compared with 799 on
the original 140 km ride.

### Changes of leg

In a separate run on the 50-waypoint route, the rider advanced almost a
kilometre every 120 ms. At the 6.35 m per reading of the table, 140 readings
cover 889 m and seldom change the target. At almost a kilometre per reading, the
140 readings of this run covered the route once and 46 of them changed the
target. These readings went through the live GPS code, so they could interrupt
an animation. The 94 updates that kept the same target averaged 10.13 ms. The 46
that changed the target averaged 12.46 ms, including measuring the new layout
and starting the animation. The browser continued the movement after that work
finished.

### Measurement conditions

A release build of `6b485c3` was measured on 23 December 2026 in Safari 26.4 on
the iOS 26.4 iPhone 17 Pro simulator running on an Apple M3 Max. The viewport
was 402 × 714 CSS pixels with animations enabled. GPS positions and clock times
were supplied to the live location code. MapKit, update checks and the separate
15-second refresh were off.

The five cases in the table were measured twice, in reverse order on the second
pass. Each pass included 16 warm-up readings per route followed by 140 measured
readings about 120 ms apart. Each reading advanced the ride by one second and
6.35 m. Safari's timer resolved 1 ms. Fractions of a millisecond in the table
are averages.

At one reading per second, a separate run of 32 readings on the original 140 km
route averaged 5.06 ms per update. P95 was 7 ms at both rates.

The measurements include the work of processing a reading and updating the open
timeline, including text changes, animation setup and any pending layout. They
exclude GPX loading, opening the timeline, waiting for the next frame, painting
and compositing.

## Code reference

In `Companion/src/lib/`, `estimate.ts` builds the table of moving times,
`position.ts` matches readings, `forecast.ts` calculates arrivals and
`daylight.ts` produces the daylight gradient. In `Companion/src/state/`,
`timeline-controller.ts` schedules redraws with `requestAnimationFrame`,
measures the rows and starts the transitions.
