# GPeeks Companion

**Concept as of 21 December 2026**

This document preserves the original product ideas and scenarios. References to
the simulation and its controls describe the retired HTML prototypes. See the
[Companion README](README.md) for current features and
[design guidelines](DESIGN.md) for the interface.

The Companion answers three questions on a ride. What comes next? How far away
is it? How much time do I have before the tightest cut-off? The bike computer
supplies the moving average. The Companion combines waypoints and notes from
GPeeks with the current position and time.

**Design for a quick glance.** The rider opens the Companion, sees “Forest
Spring · about 20 min” and puts the phone away. Make the next waypoint, distance
and approximate riding time readable without tapping or scrolling. Surface a
tight cut-off in the same glance. Keep fixed deadlines exact. A useful estimate
matters more than a perfectly placed marker or a prediction to the minute. Judge
each new feature by whether it helps that brief check.

## Contents

- [Opening a GPX file](#opening-a-gpx-file) · file picker, location and settings
- [Offline design](#offline-design)
- [Planned breaks](#planned-breaks) · waypoint proximity and optional alarms
- [Controls](#controls) · timeline, details and tap targets
- [Design](#design) · dimensions, colours, typography and stops
- [Motion](#motion) · markers, transitions, scrolling and daylight
- [Calculations](#calculations) · position, travel time, stops and deadlines
- [iOS](#ios) · SwiftUI design and references to the Mac code
- [Test cases](#test-cases) · scenarios and expected results

## Opening a GPX file

The opening screen has one primary action, **Open GPX**. Use the system file
picker to reach files in iCloud Drive or on the device. The rider manages files
in Files. Keep one active ride without a recent ride list.

- Centre the GPeeks icon and name above a blue folder button. Fade the contour
  lines into the background. Keep the settings button at the top right and the
  current location permission just below Open GPX in both colour schemes.
- On launch and on return, check permission without requesting coordinates. If
  the browser cannot report permission, offer a manual check. Tapping the status
  explains access. Only the confirmation button requests a single fix. Discard
  the coordinates. Opening a file works even if access is blocked.
- The gear opens Settings. The first row opens the
  [alarm shortcut guide](#test-the-optional-shortcut-on-your-device). Below it,
  choose a default alarm duration, enter the moving average directly or adjust
  it by 0.5 km/h per tap, change [distance settings](#recognising-a-waypoint) or
  check location access. Store preferences locally when possible.
- Cancellation leaves the screen unchanged. Check the selected file for at least
  two valid points in one track segment or route. Explain failures and let the
  rider choose again. A successful import opens the ride overview with access to
  the timeline and map.

## Offline design

This section describes the proposed product. The chapters from Controls onwards
document the timeline mockup. Where the two differ, use the left column for the
PWA.

| Proposed PWA | Timeline mockup |
| -- | -- |
| “Open GPX” replaces the active route. | The ride note still offers “Close route”. |
| Use live positions while the ride is visible and get a fresh fix on return. | Play simulates a continuous ride with known passages and stops. |
| Show the planned duration at a break waypoint. Offer a Clock alarm from now. | Set alarm requests a real alarm through the installed GPeeks Alarm shortcut. |
| Start with an offline web app. | Keep the SwiftUI details as a reference for a possible native app. |

### One active route and one file action

**“Open GPX” is the only file action.** The current ride stays available across
restarts. The original GPX stays in the rider's file storage.

| Situation | Behaviour |
| -- | -- |
| Launch without an active ride | Show Open GPX, location status and the gear. |
| Choose a GPX file | Read and validate the GPX, then open the timeline without waiting for location access. |
| Switch routes or refresh a file | Put a folder icon beside the alarm at the top right. It opens the file picker again. Allow the same file to be selected again. |
| Cancel or select an unreadable file | Keep the previous route. Explain any error. Replace the active route only after successful validation. |

The filename still opens the ride note. The speed after the @ opens the speed
editor. Remove “Close route” from the note when implementing this flow.

### What should work offline

Cache the application and its assets with a service worker. For a cold start
offline, restore the active ride directly from IndexedDB. Core use requires no
account or upload.

Keep one local ride.

- Store only the active GPX, its filename and a small session record in
  IndexedDB. Keep the last speed, progress along the track, stop context and
  live location choice. Load without waiting for iCloud or a location fix.
  Replacing the ride resets its session, even for the same filename.
- Replace the old copy in a single transaction. Briefly show **“✓ Route
  available offline”** only after both the application and the route are
  available locally. This covers the timeline. Offline maps are a separate
  question.
- Leave the original file untouched. iCloud Drive syncs the original across
  devices. Changes on the Mac reach the local copy when the rider opens the GPX
  again. This keeps the plan stable during a race.
- Request persistent storage where available. The system or user may clear local
  data. As a backup, use “Keep Downloaded” in Files for the original GPX. If the
  local copy disappears, offer “Open GPX” again.

### Position and forecast when checking the phone

The bike computer records the ride. The Companion should still be useful when
the rider turns the phone off between checks.

1. With an active ride and permission, update the position live while the
   timeline is visible. Stop location updates when the app is hidden, the screen
   locks or the ride closes. Do not record a GPS track. On return or launch, get
   a fresh position and resume live updates. Keep the plan and notes readable
   while waiting. Label the last known position with its time.
2. Match the position to the track. Beyond the selected limit of 100, 250 or 500
   m, display straight-line distance and mark times as approximate.
3. Recalculate arrivals, time left and cut-off margins from the current time and
   position. Include the last speed entered for this ride and any stops still
   ahead. The rider can enter the overall or lap average from the bike computer.
4. An unplanned hour at a shop shifts the arrival by an hour if the position
   stays the same. Isolated fixes cannot establish past passage times or exact
   stop durations. Only show confirmed values as actuals.

For the PWA, keep one active `watchPosition` subscription. Clear it with
`clearWatch` on hide or page exit. On return, ask for a fresh fix and ignore
stale callbacks from an earlier session. Apply the same waypoint and departure
rules to a live fix and the first reliable fix after a gap. Use the bike
computer average for the forecast.

**How precise does the speed need to be?** Divide distance left by average
speed. Over the last 2 km, 26 km/h takes about 4 min 37 s and 28 km/h takes 4
min 17 s. The difference is only 20 seconds. Over 50 km it grows to about 8 min
15 s. A rough speed often suffices for a nearby waypoint. Check later cut-offs
before a long stop.

A single position cannot tell when a break began. Never infer that the rider
spent the entire gap between two checks at a waypoint. See
[Planned breaks](#planned-breaks).

### Optional alarms in Apple Clock

The wheels and quick choices prepare the desired time. Once installed, the
“GPeeks Alarm” shortcut should accept the time and create a regular alarm in
Apple Clock. The rider can set a second alarm a few minutes later. The PWA has
no alarm service of its own. Test the handoff from the installed web app to
Shortcuts on a real device.

### Later checks on iPhone

- Open a downloaded 4 MB GPX through Files in Airplane Mode. Repeat with a
  cloud-only file and check that the rider can retry after downloading it.
- For the offline copy, import a GPX from iCloud Drive. After the offline
  confirmation, enable Airplane Mode, restart the phone and launch from the Home
  Screen. The timeline, waypoints, notes and speed should load without choosing
  the file again.
- Edit the plan on the Mac. Keep the previous copy until the updated file opens
  successfully. Test cancellation, an invalid GPX and insufficient storage.
- Open with location permission disabled and check again after a long
  interruption. Verify that no passage times have been invented.
- Test the optional “GPeeks Alarm” shortcut from the installed PWA in Airplane
  Mode. Create two alarms five minutes apart and verify both in Clock.
  Requesting the handoff alone does not confirm an alarm.

### References

- [WebKit storage limits and eviction](https://webkit.org/blog/14403/updates-to-storage-policy/)
- [Apple on keeping files available offline on iPhone](https://support.apple.com/guide/iphone/iphe9aff429a/ios)
- [Apple on passing text to a shortcut](https://support.apple.com/guide/shortcuts/apd624386f42/ios)

## Planned breaks

A break is a duration attached to a waypoint in the plan. The rider may check
the phone immediately, ten minutes after arriving or only after riding on. Show
the same planned duration throughout the visit. The rider never needs to start,
confirm or end a break.

### Recognising a waypoint

Use the order along the route to choose the next plausible waypoint. Measure the
direct distance to that point so a rider can reach a shop set back from the
road. Use the same waypoint radius at every waypoint. The track limit controls
the off-track warning.

| Setting | Default | Choices in metres |
| -- | -- | -- |
| Track distance limit | 100 m | 100, 250, 500 |
| Waypoint radius | 100 m | 50, 100, 250, 500 |
| GPS accuracy | 50 m | 25, 50, 100 |

Use one **Waypoint radius** control. Add half the radius, capped at 50 m, to get
the outer boundary. Show both distances below the control. Apply changes
immediately and keep the saved radius when upgrading. Ignore old departure
buffer preferences. **Reset distances** restores the three defaults.

| Waypoint radius | Automatic buffer | Outer boundary |
| -- | -- | -- |
| 50 m | 25 m | 75 m |
| 100 m | 50 m | 150 m |
| 250 m | 50 m | 300 m |
| 500 m | 50 m | 550 m |

The demo approximates approach distance from the remaining metres along the leg
and the lateral offset. After reaching an intermediate point, small changes in
offset within the track limit cannot end a break. The simulator controls motion,
including a planned stop, a shorter stop or riding straight through. Changing a
radius changes what the rider sees, never the scripted duration, speed or alarm.
Start and finish remain tied to the ends of the sample ride.

**Field test** · Check accuracy, nearby waypoints, hairpins and crossings with
real fixes. A rider on the return leg may be close to a different checkpoint. A
single nearby fix can offer a break without recording a stop. A rider can also
pass a waypoint between checks. In that case advance to the next plausible leg
without requiring a response.

### Two-way hysteresis at the current waypoint

The
[Companion documentation](../Documentation/companion.md#approaching-and-leaving-a-waypoint)
shows how the two radii apply in both directions.

Keep the inner boundary for arrival and use the outer boundary in either
direction after arrival. Between the two boundaries, keep the previous state.
The dot marks the waypoint on a straight road. Distances are in metres.

```text
                 -150 -100         0        +100 +150
                   │    │          │          │    │
Enter Reached           ├──────────●──────────┤
Stay Reached       ├───────────────●───────────────┤
              ← Approach again              Next leg →
```

| Ride in order | State |
| -- | -- |
| Approach to 120 m before the waypoint | Approaching |
| Ride to 98 m before it | Reached |
| Turn back to 120 m, then 150 m before it | Still reached |
| Ride back to 160 m before it | Approaching the same waypoint again |
| Return to 120 m before it | Still approaching |
| Reach 100 m before it | Reached again |
| Ride through to 160 m beyond it | Passed. Follow the next waypoint. |

Use the rider's position along the route to tell the incoming and outgoing legs
apart. Require a reliable on-track fix beyond the outer boundary both along the
route and in a straight line. Keep the current state on an ambiguous fix. A
rider can still pass a waypoint between fixes. Once passed, it stays passed. The
rule applies equally to waypoints with and without a planned break. Returning to
the same waypoint must never restart the full planned delay.

Keep the original forecast departure if the rider approaches the same stop
again. Count only the time left after the new arrival. Without a known
departure, add no wait and mark the forecast approximate. The finish ends the
ride at the inner boundary.

### At the waypoint

| Situation | What the rider sees and does |
| -- | -- |
| Approaching | The striped area on the right of the waypoint shows the planned duration and forecast departure. Tap it to open the waypoint details. |
| Near a planned break | Keep the arrow at the waypoint and the planned duration beside it. Keep the name tappable and show any tight cut-off warning. Omit a countdown and an assumed arrival time. |
| Set alarm | Open the existing wheels at the current time plus the full planned duration. Let the rider choose a shorter or longer interval. Only confirmation sets an alarm. Cancelling leaves the ride untouched. |
| Riding past or leaving | Automatically switch to the next waypoint once there is reliable forward progress beyond the stop. Drop any unused planned delay from the forecast. This works live and after a gap. |
| Still there | Keep the break visible while the rider remains at the waypoint, even if the scheduled departure or an alarm has passed. |

**Example** · The plan allows 30 minutes at the inn. The rider gets there at
19:49 and first checks the phone at 19:59. The app only needs to know that it is
19:59 and that the rider is at the inn. Offer 20:29. Tapping **20 min** moves
the wheels to 20:19. The timeline still shows 30 minutes planned. The alarm
controls neither the forecast nor the transition to the next leg. A confirmed
alarm in Apple Clock belongs to the rider and stays independent of the Companion
when the rider moves on.

The striped area with the clock icon is at least 44 pt high. Keep the text
beside it free for scrolling. There is no automatic timer or Web Push schedule.
The first location check cannot supply a reliable start time for a five-minute
warning or an end notification.

### Break scenarios in the original simulation

In the original simulation, the alarm used device time even when the ride clock
showed 19:59. The current simulator uses the ride clock for the whole preview.
The original script included a full stay, a five-minute stay and a ride-through.
Movement advanced the timeline in all three cases, regardless of alarm settings.

While a running demo is hidden, stop animating. When the same page becomes
visible again, advance once by the elapsed wall time at the selected playback
speed. Paused playback stays paused. On a real ride, use a fresh position and
the current time. Elapsed time alone cannot establish movement.

## Controls

**The waypoint timeline**

Read the ride from bottom to top. The blue section shows what comes next, the
distance to it and how much time you have before the cut-off.

### What stays in view

1. **At the top**, the system status bar sits above a single line,
   “Alpenbrevet.gpx @ 28km/h”. Tap the filename for the ride note or the blue
   speed to change it. The alarm stays on the right. Omit the date. On iPhone
   the system supplies the time, signal and battery indicators.
2. **In the middle**, only the timeline scrolls. Upcoming waypoints sit above
   the active leg and past waypoints below it. The next waypoint shows its name,
   arrival time and, where available, a cut-off, time margin and note preview.
3. **In the blue section**, the distance to the next waypoint appears in large
   type. Below it are the travel time at the current average speed and the
   remaining climb. The previous waypoint at the bottom shows the distance
   travelled since passing it and the time of passage.
4. **At the bottom**, the status bar stays above the safe area. Tap the left
   side to switch between “48.5 of 312 km” and “263.5 km left”. Tap the right
   side to switch between ETA and time left. The two settings are independent.

*In the mockup* · Fuel stop · On track

### Three distances

| Display | Meaning in the “Fuel stop” example |
| -- | -- |
| Left of the line | The leg from Mill to Forest Spring is 26.2 km. Its length stays constant. Only the active leg shows “km”. The other legs show one decimal place and no plus sign. |
| Large number | There are 5.7 km left to Forest Spring. The arrow moves closer as the value counts down. The text stays in place. |
| Waypoint details | The petrol station is 70 km away. That includes 5.7 km to Forest Spring, 30.8 km to the inn and another 33.5 km to the petrol station. Keeping the total in the details saves space in the list. |

Switch to metres below one kilometre. The bottom bar covers the entire ride. The
large number refers to the next waypoint only.

### Tap targets and reading notes

**Filename**

Opens the ride note with the full filename “Alpenbrevet.gpx”. Reuse the waypoint
reading view and omit the waypoint data.

**Blue and orange location arrows**

The position arrow is a passive marker. A swipe starting on it scrolls the
timeline. A tap opens nothing, even when the arrow covers a waypoint pin. The
waypoint name opens details while the rider is there. The blue circle is 37 pt
across and the orange one is 31 pt. Distance controls live in dashboard
Settings.

**Round waypoint icon or note preview**

Both open the details. Leave the waypoint name and the rest of the row free for
scrolling. Discard a tap if the finger moves more than 8 px, if the view scrolls
more than 3 px or if the touch is cancelled.

**Details**

Show the waypoint type and distance above the name. A waypoint ahead reads
“Water · in 26.0 km”. Below the name show the full note, arrival, cut-off,
margin, planned break and departure where available. Give the cut-off as “Today
at 23:26” or “Tomorrow at 23:26” and use the date and time for other days.

The map button beside Close offers Google Maps on every device and Apple Maps on
iOS, iPadOS and macOS. Below the times, show a clock and **Planned break** on
the left and a solid blue **Add break** capsule with a plus on the right. When a
break is set, stripe the row and split the capsule. The duration and chevron on
the left open the duration menu. The alarm icon on the right opens the picker at
the planned departure. Centre **Planned Departure** and the date and time on one
line below. Keep removal inside the duration menu and offer Undo in the details.
A tap outside closes only the topmost layer. See
[Changing a planned break](../Documentation/companion.md#changing-a-planned-break).

**Close route**

Only the ride note has a 44 pt high “Close route” button below the scrolling
text. It closes the note and the route in one step. The original iOS design
returns to the start screen. The mockup pauses the ride and displays “Route
closed”. Press Play to resume.

**Close just the note**

Tap ×, tap outside the panel or press Escape. Restore the scroll position. The
long note at Forest Spring tests scrolling. The mockup pauses while you read. On
the phone, time and forecasts should continue to advance behind the panel.

### Average speed and alarms

The speed after the @ and the “About … at Ø … km/h” line open the same picker.
Before confirming, the rider sees the next arrival, remaining stops, finish time
and difference from the previous estimate. “Apply from here” sets the speed from
the current position. Reopening the panel shows the last confirmed value.
Closing discards only the pending edit.

The timeline header and the waypoint share an alarm picker. The header suggests
the planned duration from now at a break. The waypoint uses the planned
departure when available. The wheels and three quick choices only change the
selection. “Set alarm” inside the panel confirms it and closes the panel.

*In the mockup* · Break at CP 3 · Tight cut-off · 15 min late

### Simulator

Use `just companion sim` locally or `just companion ngrok sim` on a phone. The
[simulator controls](README.md#simulator) run in the real timeline. Keep the
floating button movable and the panel within the safe area. Let the rider hide
the controls without changing scroll position or interrupting playback. The
green dot indicates playback when the panel is closed.

A simulated location follows the selected GPX. The simulator can change the
accuracy, move off track or lose the signal. Let the normal position and
forecast code decide how the timeline responds. Keep the simulation and its GPX
in memory until reload.

## Design

**Dimensions, colours and typography**

These values describe the current preview. For the first SwiftUI layout, use one
point per CSS pixel at the default text size. Measure x from the left edge of
the visible timeline.

### Layout from left to right

| Element | Position and size in pt |
| -- | -- |
| Leg length | Column from x = 5 to 29, centred at 17. Read from bottom to top. Inactive values are grey. The active value is blue on the track and orange off it. The moving circle may briefly overlap the number. |
| Line | An inset of 15 plus 27 places the left edge at x = 42. Width 3, centre 43.5. Blue between the two active waypoints, neutral elsewhere. At the start and finish the line ends inside the icon. |
| Icons | Ordinary waypoint diameter 29, next waypoint and location arrow 37. Centre each at x = 43.5. Arrow size 23. Leave a light ring of 4 around it, then 4 of blue at 17% opacity. Minimum tap target 44 × 44. |
| Text | Start at x = 15 + 62 = 77. Align the text to the same edge on and off the track. Leave 9 on the right inside the section. |
| Active section | From x = 0 to width − 27. Flush and square on the left. Both right corners have a radius of 24. Square the top at the finish and the bottom at the start. Use a fine blue inner border at 9% opacity. |
| Daylight times | Right column width 27. Centre a 16 pt icon below the vertical time label. The background gradient spans the entire width. |
| Compact layout | At widths of 370 or less, use 23 on the right and start the text at x = 70. On short screens reduce vertical padding first. Preserve the distance column and tap targets. |

Both previews use the full dynamic viewport and respect the device safe areas.
The system supplies the status bar and home indicator. Keep the simulation
button and its panel exclusive to the preview.

Design for portrait on phones. In landscape on touch devices, show a phone icon
and “Turn your phone upright” over the current screen. On rotation back, dismiss
the prompt and keep the ride, settings and open panels intact. This leaves the
desktop preview free to resize. For an installed PWA, request
`"orientation": "portrait"` in the manifest where supported.

### Type sizes

Use the system font with tabular digits for changing numbers. Support Dynamic
Type on iOS. Allow rows and the active section to grow at larger sizes, then
measure the layout again.

| Role | Size and weight |
| -- | -- |
| Distance left | Up to 36 pt, bold 700, line height 1.2 and tracking −0.05 em. In the browser use 8.35% of the viewport width, clamped to 23–36. On narrow devices use 21–26. |
| Active waypoint | 21 pt, weight 650, tracking −0.035 em. Filename 17 pt bold. Speed 17 pt semibold in blue. Reduce both to 15 pt at widths up to 370 pt. Other waypoints use 15 pt bold. |
| Section labels | 12 pt, weight 650, capitals, tracking +0.055 em. Use blue for “Up next”, “To waypoint” and “You are here”. |
| Time and note | Active metadata 15 pt, otherwise 13. Estimates and previews 14. Limit the preview to two lines at line height 1.4. Use a 2 pt left border, inset 9 and top gap 10. Add a subtle chevron on the right. |
| Edge columns | 11 pt, weight 600, compact 10.5. Daylight times use weight 650. Rotate each complete line of text by −90°. |
| Reading panel | Body 20 pt at line height 1.48. Data 15 pt. Panel width up to 340, padding 18, radius 26. The mockup scrolls the text at 56% of the window height or 460 pt, whichever comes first. Fade the last 24 pt while more text follows. |

### Asset catalogue colours

| Role | Light | Dark |
| -- | -- | -- |
| Background | #FFFFFF | #161719 |
| Primary text | #121419 | #FAFAFA |
| Secondary text | #606873 | #B6BEC7 |
| Line | #DCE1E6 | #454950 |
| Active | #0067DB | #61AFFF |
| Active background | #EDF6FF | #132A41 |
| Margin | #13734A | #70DFA9 |
| Warning | #AA4605 | #FFAF68 |
| Night | #EBE9F5 | #241D30 |
| Sun | #8A4408 | #FFCE8F |
| Twilight | #634767 | #E5C4EA |

The values are sRGB hex codes. Always pair status colours with words or symbols.
Suitable SF Symbols include an alarm clock, location arrow, flag, tick, pause,
sunrise and sunset.

### Drawing a stop

Show the plan to the right of the waypoint name and arrival. Put the full note
preview below both columns. Use 2 px stripes every 8 px at 130°. Meet the
rounded upper right corner of the active section. After passing, use muted
stripes and keep only the planned duration. Without a stop, the waypoint text
uses the whole width.

## Motion

**Layout and motion**

The route determines the order. Measured row heights determine screen positions.
A 30 km leg can occupy the same vertical space as a 15 km leg.

### A shared coordinate system

Sort the data from start to finish and display the rows in reverse order. In
SwiftUI use a vertical scroll view with stable waypoint IDs. Measure the
contents at their available width first. For each row store the icon centre and
diameter and text bounds in content coordinates.

Draw daylight, twilight and night first, followed by the active background, then
the line, content and icons. Keep the location arrow in front. Distances on the
left and daylight times on the right share these measurements. Decorative layers
let touches pass through.

```text
centre = (lowerY + upperY) / 2
minimum distance between icon centres =
max(72, labelHeight + largerDiameter + 16)
```

Show the label on the left only when at least 98% of it is visible.

### Moving the arrow by distance

**A** is the previous waypoint below, **B** the next one above. **s** is the
distance travelled along the track. The y axis increases downwards. The arrow
moves between the icon centres while the text stays in its own space.

```text
f = clamp((s − sA) / (sB − sA), 0 … 1)
arrowY = yA + f × (yB − yA)
remaining = max(0, sB − s)
```

With 40% of the leg left, 40% of the visible gap lies above the arrow. Stop
duration and note height have no effect on that fraction. Group waypoints at the
same distance and guard against division by zero.

At km 189.6 between Valley Fountain and Mountain Hut, the leg runs from km 182
to km 196. The arrow has covered 7.6 of 14 km. That leaves 6.4 km to the hut,
about 45.7% of the visible leg.

*In the mockup* · Position at km 189.6 · About 40% left

### Approach and transition

1. For a distance *d* in pt between arrow and icon, set icon opacity to
   `clamp((d − 20) / 24, 0 … 1)`. The arrow merges with the destination and
   reveals the tick again as it moves on.
2. Fade in gold only on approach to the upper icon. With
   `u = clamp((40 − d) / 33, 0 … 1)` the fraction is `u² × (3 − 2u)`. Use a 155°
   gradient from #F1B33C to #BD7105 in light mode and #FFE39A to #FFBA37 in dark
   mode. Let a soft glow extend beyond the ring.
3. Switch legs only after a confirmed passage. Measure the bounds of the rows,
   arrow, daylight bands, edges and active section before and after the switch.
   Translate the new layout back to the old positions and animate those offsets
   to zero. This preserves the visual identity of the waypoint.
4. Move the active section over 730 ms using `cubic-bezier(0.36, 0, 0.24, 1)`.
   At 44% its top edge rises at least 46 pt from its initial position. Fade in
   the new values from 36%.
5. Hold gold for the first 24% of a 940 ms animation after passage, then fade it
   out. At the final destination the tick stays gold. With Reduce Motion
   enabled, switch legs without the sweep or glow.

*In the mockup* · Next leg · Finish

### Following the rider and scrolling freely

On opening the ride or switching legs, bring the active section and location
text into view. Show complete upcoming waypoints above it where space permits. A
nearby twilight band can use the spare space. Keep the previous passage and the
large value legible.

Switch to free scrolling at 45 pt from the target position. Show “Find me” with
a direction and the current kilometre 68 pt above the bottom of the phone.
Preserve the top visible row ID and its offset when the leg changes. Tap “Find
me” to resume following. Touching the timeline interrupts any animation.

### Night behind the timeline

The background represents the expected time at each point on the route. As the
forecast changes, the bands move along the list. The phone retains its chosen
light or dark appearance.

Use the current time, route position and estimated arrivals for live daylight.
Include upcoming stops. The planned start and desktop daylight preference only
affect the preview before the first position is available. A single position and
time give the background its local daylight, twilight or night colour, even
without an arrival estimate. Leave the background plain until both are known.

Colours from day to night. Reverse the order in the morning.

| Position | Light | Dark |
| -- | -- | -- |
| 0% · Sunset | #FFFFFF | #161719 |
| 18% | #FFE3BF | #4C3021 |
| 50% | #F3D9DB | #40283B |
| 100% · Nightfall | #EBE9F5 | #241D30 |

Keep the entire colour transition between the two marks. The day stays plain
until sunset and returns to plain at sunrise.

Keep arrival and departure at the same pin. When both ends of twilight fall at
one position, use a 12 px striped band across the background above the waypoint.
Omit the two times. If the rider goes straight through, recalculate the light
from the actual ride. When a stay spans both dusk and dawn and the light is the
same on departure, omit the band.

For twilight on the road, interpolate each event in time between departure and
the next arrival. On the right mark both edges of twilight with short horizontal
lines and join them with dots. Place the start time below the lower line and the
end time above the upper line. Put each icon below its time, or beside it when
space is tight. Keep the marks aligned with the gradient as the rider passes
them.

*In the mockup* · Sunset · Before sunrise

## Calculations

**Ride progress, forecasts and deadlines**

Keep the imported plan intact. Store confirmed passages, speed changes and stops
in a separate ride session. All views share one forecast.

### Which position should the timeline use?

The mockup takes distance along the route and offset from the sliders. On iOS
project the last usable GPS fix onto a plausible track segment. Store distance
along the route and shortest distance from the track separately.

| State | Transition and display |
| -- | -- |
| On track | Match the rider up to and including the selected limit, initially 100 m. Use the previous position and direction of travel to identify likely segments. Avoid jumping to the return leg at a crossing. |
| Off track | Beyond the limit, keep the same next waypoint. The orange arrow moves alongside the line. Show “Off track” above the large straight-line distance to the waypoint. Below it show the shortest distance to the track and “Times are approximate”. The clock, progress and daylight bands continue to advance. |
| Back on track | Once the position matches a plausible segment again, recalculate from the current time and new position. In this example, returning to the same point after eight minutes uses exactly eight minutes of the margin. |
| Uncertain fix | Give this its own state on iOS. If permission is missing, the fix is stale or several segments are equally plausible, display the last known position with its timestamp. Confirm a passage only with reliable evidence. |
| Finish | Keep the final destination active. A tick and “Finished!” replace the distance left. Record the arrival time and ride duration, set remaining values to zero and disable speed entry. |

**Straight-line distance and time** · Measure directly from the current location
to the waypoint coordinates and label this distance “direct” in the details too.
Base time estimates on a plausible position along the planned leg, moving speed
and remaining stops. The straight line may be impossible to ride. Keep planned
leg lengths in the margin. Mark estimated distance in the bottom bar, ETA, time
left, future arrivals, departures and time margins with “≈”. The clock,
confirmed passages and fixed cut-offs remain exact.

**Simulation** · Each example leg follows a semicircle with radius equal to its
length divided by π. The slider moves the rider inwards. Play advances the rider
and brings them back to the track over the last kilometre. On iOS, use actual
fixes to establish return and passage. Proximity or projection alone cannot
confirm a visit.

*In the mockup* · At the limit · Off track · Back on track

### Forecast from now

Calculate in metres, seconds and absolute timestamps. Round only for display.
For a future waypoint B, add up the remaining travel and stops before arrival.

```text
Moving time to B in seconds at a set speed =
(metres left to B × 3.6) / speed in km/h

Arrival at B = now + moving time to B
             + estimated wait until departure, if known
             + full stops between here and B

Departure from B = arrival at B + stop at B
Margin at B = cut-off at B − arrival at B
Time left = arrival at finish − now
```

The stop at B affects later waypoints only. A confirmed passage takes precedence
over a prediction. Planned stops hidden in the Mac view can still affect ETA.

Until the first speed entry, use the difference between planned times for the
remaining route. On the Mac, `TimeEstimate.elapsedTime(at:)` already includes
regular breaks. Add waypoint stops separately. With a manually set speed the
mockup uses moving time plus the individual planned stops. Avoid adding another
allowance for breaks.

> **Example** · Riding 15.6 km at 22.1 km/h takes about 43 minutes to the petrol
> station. On track, the large value follows the track. Remaining climb is the
> sum of positive elevation changes ahead on the same leg.

### Speed changes that preserve elapsed time

The header displays the chosen speed. Until the rider sets one, show the planned
average for the rest of the leg, or the next leg during a stop. Open the picker
with the displayed value rounded to the nearest 0.5 km/h. The “Fuel stop”
example starts with 28 km/h set at km 48.5.

Use two wheels like the alarm picker. The left wheel sets whole km/h and the
right wheel selects 0 or 5 tenths. Use the device’s decimal separator. Start at
25 km/h if no estimate exists. Allow 0.5 to 99.5 km/h and disable “Apply from
here” at zero. Update the preview as the rider taps or drags each wheel.

Record the time, position and speed at each confirmation. Apply the new speed
only to the kilometres ahead. Preserve completed legs, passage times and past
stops. Setting 30 km/h again still takes effect from the new position. Include
every remaining stop in the forecast.

In “On track”, setting 30 km/h at 01:48 at km 189.6 gives a finish time of
06:32. The remaining 122.4 km take 244.8 minutes of riding plus 40 minutes of
stops. The preview displays whole clock minutes. Change to 28 km/h at Mountain
Pass, km 225, and back to 30 km/h at Old Bridge, km 243.1. The forecast retains
the slower 18.1 km between them, giving a new finish time of 06:35.

### Four ways to handle a stop

The rider reaches Mountain Hut at 02:10. The plan allows 15 minutes there.
Mountain Pass is 110 minutes of riding away with a cut-off at 04:40.

| Stop | Departure | At the pass | Margin |
| -- | -- | -- | -- |
| Ride through | 02:10 | 04:00 | 40 min |
| 5 min | 02:15 | 04:05 | 35 min |
| 15 min | 02:25 | 04:15 | 25 min |
| 25 min | 02:35 | 04:25 | 15 min |

Play the first three cases in the demo. The normal ride includes the full stay.
The fourth is a calculation example for iOS. Count time saved by riding through
only once the rider passes the waypoint. Keep the planned duration visible in
grey.

**On a real ride**, expect gaps between checks. Keep the active leg stable
through small GPS changes. A single fix near a waypoint cannot establish whether
the rider stopped or when a stop began. The track distance limit applies only to
track matching.

If the next reliable fix places the rider clearly beyond the waypoint on the
outgoing leg, show the next waypoint immediately. Recalculate from now and drop
the past stop from the forecast. Leave its duration unknown unless observed or
confirmed. Riders can put the phone away without starting a timer or confirming
a departure.

While stopped, avoid counting elapsed time twice. The sample ride has known
times. For a real ride with unknown arrival, keep the full duration as plan
metadata. Use the later of now and the last reliable forecast departure as a
provisional starting time for the next leg. If no such forecast exists, estimate
from now and mark times as approximate. Recalculate from the current position on
departure. Never add a fresh full stop on every check. During an unplanned halt
between waypoints each minute costs a minute of margin.

*In the mockup* · Ride through · Stop for 5 min · Full stop

### Deadlines and midnight

For a negative margin show “15 min late” in an orange capsule. Use the absolute
value. In SwiftUI give the capsule 8 pt of horizontal and 2 pt of vertical
padding, or 6 and 1 in compact rows. Use #FFAE54 in light mode, #FFAF68 in dark
mode and #381B00 for the text. From zero to just under 20 minutes show orange
text without a background. At 20 minutes and above use green, or a neutral tone
for rough estimates. On the Mac, `RouteTimes.reserve` uses 10% of planned
elapsed time with a minimum of 15 minutes. Keep 20 minutes for a visual match to
this mockup. Agree on a shared rule before releasing both together.

Read cut-offs with their date and time zone offset. Compare absolute timestamps
across midnight. Display route times in the time zone of the start, as on the
Mac. Add “tomorrow” or a day offset. Real alarms use local device time.

The alarm preview compares all upcoming cut-offs with the proposed departure.
Show the margin for each visible deadline. Recalculate after a speed change or
early departure.

## iOS

> **Native implementation reference.** The GPX fields, calculations, state model
> and view interactions also apply to the proposed web app.

**SwiftUI implementation**

This native design separates the existing GPeeks model, ride progress and
interface. File paths refer to the Mac project.

### 1 · GPX and shared calculations

The current `Package.swift` defines a macOS executable. Extract the data model
and calculations into a shared Swift library. Since `Waypoints.swift` also
contains AppKit code, first separate the required types and reading logic from
window state and desktop export.

| Existing file | What to reuse or extract |
| -- | -- |
| GPX.swift | `GPXLoader.load(url:)`, `GPXTrack`, `Waypoint`, track distances and segment boundaries. `stats(in:)` supplies leg data and `coordinate(at:)` the position on the track. |
| Waypoints.swift and WaypointMapping.swift | Waypoint types, file settings, symbol interpretation and handling of GPX variants. Preserve the values from the plan. |
| TimeEstimate.swift and RouteTimes.swift | Moving time, regular breaks, stop durations, arrival and margin. Compare planned times calculated from the file with the current forecast. |
| DaylightPlan.swift | Recompute solar position, night sections and transitions using predicted arrivals. The Mac uses thresholds of −0.833° and −6°. Allow for long stops and multiple nights. |

See `Documentation/file-format.md`, `Documentation/time-estimate.md` and
`Documentation/times-and-daylight.md`. Check parity with the existing tests in
`Tests/GPeeksTests/GPXLoaderTests.swift` and `TimeEstimateTests.swift`.

### 2 · Opening a file and working locally

Choose a GPX file using
[SwiftUI fileImporter](https://developer.apple.com/documentation/swiftui/view/fileimporter%28ispresented%3Aallowedcontenttypes%3Aallowsmultipleselection%3Aoncompletion%3Aoncancellation%3A%29).
Start access to the security-scoped URL for the duration of the read and release
it afterwards. Save a local copy and separate ride state for offline use.

- Keep track segments separate. Use route points if the file only contains a
  route. Accumulate distances along the track, excluding gaps between segments.
- Read name, coordinates, elevation and `desc` as the note from `wpt`. Fields in
  `gpeeks:waypoint` take precedence in the `urn:gpeeks:gpx:1` namespace. `stop`
  uses minutes in the file and seconds in the Swift model. `cutoff` is an ISO
  8601 timestamp.
- Preserve `kind`, `stage`, `sym`, `label` and hidden waypoints. Strip a known
  name suffix only on an exact match. Fill missing values from comment, symbol,
  type and name.
- Read the ride note and plan from `gpeeks:notes` and `gpeeks:settings`. Hidden
  waypoints may appear in `gpeeks:hidden`. Calculate distance, forecasts and
  daylight locally.
- In planning mode, show elapsed time if no start time is available. During a
  ride, base the forecast on a reliable current time. Omit the margin without a
  deadline and omit climb figures without elevation data.

### 3 · State and responsibilities

One possible division of responsibilities in the iOS code. The names are
suggestions. The HTML prototype uses shared simulation state.

```text
RidePlan        Track, waypoints, start, time zone
RideSession     Position, passages, stops, speed changes
RideForecast    Arrivals, departures, margins, daylight
TimelineLayout  Rows, icon centres, focus, edge labels
ViewState       Scroll anchor, units, open panel
```

Link each passage to the plan with a stable ID. A list index can change when
sorting. Render each view from one consistent snapshot. GPS and the simulation
feed the same calculations with position and time. Use a controllable clock for
tests.

Save ride state locally after each confirmed event. After a restart, load the
last state first and check the new location. Mark gaps as uncertain. Without
measurements, the duration of individual past stops is unknown.

### 4 · Views and updates

```text
RideView
  Filename @ speed · alarm
  ScrollView
    Daylight and active background
    Timeline with waypoints and stops
    Location arrow and edge labels
  “Find me” above the status bar
  Distance and time
  Sheet for details, speed or alarm
```

Use an `HStack` for the header. Only the filename can shrink. Truncate it with
“…” using `lineLimit(1)` and `truncationMode(.tail)`. Keep @, speed and alarm at
their intrinsic widths. Filename and speed are separate buttons, each 44 pt
high. VoiceOver reads the full name.

A custom
[SwiftUI Layout](https://developer.apple.com/documentation/SwiftUI/Layout) can
cache measurements for variable row heights. Measure again when the width, text
size, row type or note changes. During normal movement update only the arrow
position, numbers and opacity. Animate the entire layout only on a change of
leg.

Draw the daylight bands together behind the rows. Reuse views for the previous
and next waypoint IDs through the transition. Place the bottom bar outside the
scrolling region. Derive time from timestamps so a suspended timer cannot lose
elapsed time.

For VoiceOver announce each distance with the unit and reference waypoint, such
as “33.5 kilometres from the inn”. Avoid reading the vertical labels twice or
announcing every change in metres left. With Reduce Motion on, update positions
immediately.

### 5 · Location and optional map

Request
[location permission](https://developer.apple.com/documentation/CoreLocation/requesting-authorization-to-use-location-services)
only when the rider activates location. Start with “While Using the App” for
foreground use. Keep the plan and notes readable without permission. Stop
location updates while the screen is locked. Resume with a fresh position when
the ride becomes visible again.

Store the rider’s distance limit separately in `@AppStorage`. Take choices up to
500 m from `GPXLoader.offTrackChoices` and default to 100 m. Reassess the same
position immediately after a change, keeping time, speed and past passages
intact. The mockup retains this choice across scenarios and stores it locally
when browser storage is available. The Mac function
`GPXLoader.distance(of:along:)` matches imported waypoints to a track point with
its own limit. For the rider, find the nearest plausible segment between two
coordinates. Keep the last reliable position if the match is ambiguous. For
straight-line distance use two CLLocation values for the current fix and
waypoint and call `location.distance(from: waypoint)` to obtain metres. Store
the display mode separately from planned distance and forecast confidence.

The map is a secondary view. Use
[MapKit and MapPolyline](https://developer.apple.com/documentation/mapkit/mappolyline)
to draw a line for each continuous track segment. Share waypoint IDs, current
position and forecast with the timeline. Restore the scroll anchor on return.
The simulator supports GPX import and an offline route preview.

### 6 · Setting an alarm in Apple Clock

Use two 24-hour time picker wheels. Each wheel measures 88 × 176 pt in the
preview, with a 40 pt selection row and 30 pt digits. Set hours and minutes
separately. Tapping “20 min” selects the current time plus 20 minutes. Set a
second alarm a few minutes later if needed.

**Default alarm duration** · In Settings, choose 5 to 120 minutes in five-minute
steps. Start at 20 minutes and store the preference locally. Use it when the
current waypoint has no planned break or the rider is between waypoints.
Changing this value never inserts a stop into the plan.

**Quick choices** · Offer 10, 20 and 30 minutes from now. The planned break and
default duration set the wheels when the picker opens. The three choices stay
fixed.

At a stop, the header suggests the full planned duration from the time the
picker opens. The waypoint always opens at the latest planned departure, even
after an edit. A time already reached means the next day. On iOS check the
device date, time zone and next actual occurrence before confirming.

**Time source** · Use the phone clock for real alarms. In the simulator, show
**Current Time** beside **Start** in the control panel. Use that same simulated
minute and the planned start offset for the wheels, quick choices and interval.
Without a planned start, use the device time zone. Keep the chosen time fixed as
the minute changes and refresh the interval. Each quick choice starts from the
current minute. Reopening from the header within two minutes at the same point
restores the last requested time to simplify setting a second alarm. Keep the
remaining duration in the header and the arrival comparison below the quick
choices. Clock manages all real alarms.

**Cut-off preview** · Both entry points use the timeline's plan before the first
GPS fix and its forecast afterwards. For an alarm at the current position,
subtract the remaining wait from the selected interval. Between stops, add the
entire interval.

For an alarm at an upcoming waypoint, subtract its planned departure rounded to
the displayed minute from the alarm time. Apply the difference only to points
farther along the route. An alarm before arrival or a departure already past in
a plan without a GPS fix leaves the comparison unchanged and shows a warning.
With durations alone, compare the selected duration with the planned break. Use
the same rule for quick choices and folded deadlines. Keep all other breaks and
speed changes. The preview never changes the ride or its ETA.

Show the finish above the next two cut-offs, filling unused places with the
nearest stage ends. Compare current and proposed arrivals side by side. Give the
proposed arrival an orange margin below 20 minutes and an orange pill for
lateness. Keep day offsets and mark approximate estimates. Mark a quick choice
orange if any cut-off would have zero or negative margin. Keep it selectable.

A dotted line to the finish indicates intervening stops. Expand remaining stage
ends and cut-offs in place on request. Hide the expansion button until the next
visit. Hide the comparison after finishing the ride.

**Preferred handoff** · The current design can call an installed shortcut. A
[Shortcuts URL](https://support.apple.com/guide/shortcuts/apd624386f42/ios)
sends the encoded time as text. Opening Shortcuts alone cannot confirm that an
alarm was created. Report “Alarm requested” and let the rider check in Clock.

```text
shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=20%3A36
```

#### Test the optional shortcut on your device

Open **Settings → Alarm shortcut** on the opening screen. Use one scrollable
page at `#alarm-setup`. Keep all three sections visible and show the result
question beside the test. The header and browser Back both return to Settings.
The timeline invokes the named shortcut directly on confirmation.

1. **Set test alarm** requests a real alarm ten minutes from the device time at
   the tap, using the same handoff as the timeline. Show the expected time, ask
   the rider to check Clock and delete the test alarm. Only **Yes, it worked**
   records success. No shortcut yet? Skip the test to create it.
2. If the shortcut is missing or the test failed, offer setup and repair. The
   browser has no reliable way to detect whether Apple Intelligence can create a
   shortcut. Avoid checking the OS in the user agent.
   [Safari freezes that value](https://webkit.org/blog/17640/webkit-features-for-safari-26-2/).
   - With
     [Apple Intelligence on iOS 27 or later](https://support.apple.com/en-euro/guide/shortcuts/apd84c576f8c/ios),
     tap **Copy prompt**, then **Create shortcut** and paste the description.
     Verify the exact name and the dynamic time input before saving. Each run
     should add one alarm labeled **GPeeks**, keep existing alarms and open the
     Alarms tab in Clock.
   - Offer a collapsible preview. Copy the prompt only on a tap. The
     [Clipboard API](https://webkit.org/blog/10855/async-clipboard-api/) needs a
     secure context. On the local HTTP preview, try copying the selected text
     directly. If copying fails, leave it selected and explain how to copy
     manually. Copying never confirms setup or opens Shortcuts.
   - Without the description field, follow **Set up manually or repair**. Add
     **Get Dates from Input** with **Shortcut Input** as the source. GPeeks
     sends a local time as text, for example `20:29`. Add **Create Alarm** from
     Clock, use the resulting date for the time, set the label to **GPeeks** and
     leave Repeat off. Add **Open Tab** from Clock, choose **Alarms** and save.
3. **Open existing shortcut** lets the rider
   [open the named shortcut](https://support.apple.com/guide/shortcuts/apda283236d7/ios)
   without running it. Show all three actions together in one ordered list.
   Older shortcuts may need the final
   [Open Tab](https://support.apple.com/en-ca/101583) action to show Alarms.
4. After creation or repair, return to the test. Opening Shortcuts or returning
   to the page never counts as success. **Forget setup confirmation** clears
   only the local preference. Verify a time after midnight as well.

**App-specific alarm option** ·
[AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
supports authorisation and scheduling for an app’s own alarms. Treat this as a
separate option. Do not promise that those alarms will appear in the user’s
personal Clock list.

## Test cases

The scenarios below use fixed points on the original 312 km example ride. They
preserve the expected outcomes for future testing.

### Position, display and notes

| Load case | Expected result |
| -- | -- |
| Fuel stop | The rider has covered 48.5 of 312 km. Tap the bottom left for 263.5 km left. Switch the right side independently between ETA and time left. Tap the petrol station icon for a distance of 70 km. |
| Long note | Tap the two lines at Forest Spring. Scroll through several screens of text. The name stays fixed. Closing restores the same viewport. A swipe opens no panel. |
| Start | The start is at the bottom. The active section has a square bottom edge. The line ends inside the start icon. |
| 40% left | About two fifths of the line lie above the arrow. Press Play. The number stays in place as the marker moves towards the hut. |
| Mountain Pass | The arrow glows gold on passage. Old Bridge becomes the next waypoint. Free scrolling preserves the viewport. “Find me” returns to the active leg. |
| Finish | The top edge is square. At 312 km a tick and “Finished!” appear. The simulation ends. Time and distance left are zero. |

### Stops, speed and alarms

| Load case | Expected result |
| -- | -- |
| Before the inn | The striped area beside the inn shows a 30 minute stop and departure at 20:19. The 33.5 label sits above the stop towards the petrol station. |
| Arrive at the inn | At 19:49 show 30 minutes planned. The header and waypoint alarms both suggest 20:19. |
| At the inn | At 19:53 show the same 30 minutes. The header suggests 20:23. The waypoint keeps 20:19. |
| Inn · 10 min later | At 19:59 show 30 minutes planned. The wheels suggest 30 minutes from now. Tap 20 min to shorten the interval. Cancelling or confirming must preserve the plan and ETA. |
| Back on the bike | The petrol station is 15.6 km ahead. The inn is 17.9 km behind. The planned duration is grey beside the inn. |
| Ride through | Skip the 15 minute stop at CP 3. Arrival at the pass is 04:00 with a 40 minute margin. Finish at 08:40. |
| Short stop | Five minutes at CP 3 give a 35 minute margin at the pass. Finish at 08:45. |
| Break at CP 3 | At 02:10 show 15 minutes planned. The alarm suggests 02:25. The rider continues automatically after the simulated stay. The pass has a 25 minute margin. Finish at 08:55. |
| 30 → 28 → 30 km/h | At km 189.6 tap the speed at the top and apply 30. Move the time slider to Mountain Pass and apply 28, then set 30 again at Old Bridge. Finish at 06:35. Each edit preserves the current time, position and previous passages. |
| Two alarms | Tap the clock, choose 20 min and confirm. Reopen, move the wheels five minutes forward and confirm again. Check both GPeeks alarms in Clock. |

**Alarm preview checks**

- In “On track” at the default speed, a 20 minute break now leaves 30 minutes at
  Mountain Hut and only 5 at Mountain Pass. The 30 minute choice is orange.
  Selecting it shows 5 minutes late. Close the alarm and verify the ride ETA is
  unchanged.
- In “Inn · 10 min later”, the forecast includes 20 minutes of waiting.
  Selecting 20 minutes preserves the 25 minute margin at the pass. Selecting 30
  minutes reduces it to 15. The remaining wait is known only in the demo.
- Choose 5 minutes in Settings. Check the wheels start 5 minutes ahead between
  stops and 30 minutes ahead at the inn. Both show the same 10, 20 and 30 minute
  choices. Resetting distances must preserve the preferred duration.

### Track distance and daylight

| Load case | Expected result |
| -- | -- |
| Limit | At the exact limit the rider is on track. With the default limit set the offset to 101 m. An orange warning and direct distance appear. At 100 m the display returns to 6.4 km along the track and ETA without “≈”. |
| Off track | With the default limit, Mountain Hut is 5.7 km away in a straight line at an offset of 240 m. Arrival ≈ 02:10, cut-off 03:00 and ETA ≈ 08:55. Press Play to move the arrow and reduce the direct distance. |
| Change limit | At 240 m from the track with the 100 m limit, tap the orange arrow. The timeline stays open. Return to the dashboard and choose 500 m in Settings. Reopen the timeline and check that the warning has disappeared. Restore 100 m in Settings and check that the warning returns at the same position. At the exact limit the rider is still on track. |
| Return | After an eight minute delay, the hut has a 42 minute margin. Finish at 09:03. |
| Tight cut-off | Five minutes of margin at the pass. Orange text without a capsule. |
| 15 min late | The arrival at 04:55 is after the 04:40 cut-off at the pass. “15 min late” appears in an orange capsule. Check the details too. |
| Evening | Sunset at 23:15, nightfall at 23:45. Icons sit below the times with a dotted line between them. |
| Morning | At 03:40 it is still dark before the pass. Dawn starts at 04:48, Old Bridge is at 05:08 and sunrise at 05:18. Daylight appears behind the waypoints. |

### Additional device checks

- Keep the timeline visible. Ride through one planned break and leave another
  early. Both departures advance the timeline without a tap. Verify that GPS
  drift, an alarm going off or a planned departure time alone cannot do so.
- Hide the running demo at CP 3 and return after its simulated departure. Expect
  the current simulated leg. Repeat with playback paused and verify that the
  position stays put.
- Put the phone away before a planned stop at Mountain Hut. Reopen it well along
  the leg to Mountain Pass. The first screen should show the pass and the time
  left to reach it. Check that the hut stop adds no further delay and that the
  app leaves the actual departure time unknown.
- Compare a real GPX file with the same ride on the Mac. Include missing
  elevation, unknown symbols, hidden points, identical distances and multiple
  track segments.
- Test denied location access, low accuracy, crossing tracks, an unplanned stop,
  a locked screen and a restart during a stop.
- Use the timeline with large text, VoiceOver and Reduce Motion. After changing
  text size all icons and labels must still align.
- Test the shortcut on the iPhone with device time. Check a missing shortcut,
  cancellation, two separate alarms and a change of day.
