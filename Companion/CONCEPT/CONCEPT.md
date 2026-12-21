# GPeeks Companion

**Concept as of 21 December 2026** · [Open GPX](open.html) ·
[Timeline](timeline.html)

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

**Current priority** · Finish the design and interaction of the waypoint
timeline. Then try an offline progressive web app (PWA). The mockup uses a
simulated ride while the design is under review.

## Contents

- [Opening a GPX file](#opening-a-gpx-file) · file picker, location and settings
- [Offline design](#offline-design)
- [Breaks and reminders](#breaks-and-reminders) · arrival, departure and
  optional Web Push
- [Controls](#controls) · timeline, details and tap targets
- [Design](#design) · dimensions, colours, typography and stops
- [Motion](#motion) · markers, transitions, scrolling and daylight
- [Calculations](#calculations) · position, travel time, stops and deadlines
- [iOS](#ios) · SwiftUI design and references to the Mac code
- [Test cases](#test-cases) · scenarios and expected results

## Opening a GPX file

The [opening screen](open.html) has one primary action, **Open GPX**. Use the
system file picker to reach files in iCloud Drive or on the device. The rider
manages files in Files. There is no dashboard or recent ride list.

- Centre the GPeeks icon and name above a blue folder button. Fade the contour
  lines into the background. Keep the settings button at the top right and the
  current location permission just below Open GPX in both colour schemes.
- On launch and on return, check permission without requesting coordinates. If
  the browser cannot report permission, offer a manual check. Tapping the status
  explains access. Only the confirmation button requests a single fix. Discard
  the coordinates. Opening a file works even if access is blocked.
- The gear opens Settings. Enter the moving average directly or adjust it by 0.5
  km/h per tap. Choose 100 m (default), 250 m or 500 m as the maximum distance
  from the track. The location row opens the same access panel. Store the two
  preferences locally when possible.
- Cancellation leaves the screen unchanged. The demo reads the selected file in
  memory and checks for at least two valid points in one track segment or route.
  Show the filename and point counts on success. Explain failures and let the
  rider choose again. The demo saves no file, path or history.
- The link after a successful check opens the separate
  [timeline](timeline.html). It uses a fixed sample ride with its own speed
  changes. The two demos share the track distance preference when they share
  browser storage.

## Offline design

This section describes the proposed product. The chapters from Controls onwards
document the timeline mockup. Where the two differ, use the left column for the
PWA.

| Proposed PWA | Timeline mockup |
| -- | -- |
| “Open GPX” replaces the active route. | The ride note still offers “Close route”. |
| Get a location fix and recalculate times when the rider checks the phone. | Play simulates a continuous ride with known passages and stops. |
| Offer a break and optional Web Push reminders. Keep the Clock shortcut available for naps. | The timeline shows two simulated banners. Alarms are also simulated unless the rider enables the shortcut. |
| Start with an offline web app. | Keep the SwiftUI details as a reference for a possible native app. |

### One active route and one file action

**“Open GPX” is the only file action.** The current ride stays available while
the app is open. The original GPX stays in the rider's file storage.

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
offline, the rider can use “Keep Downloaded” in Files and select the GPX again.
Core use requires no account or upload.

**Optional later experiment** · Resume a single active ride after a restart
without another file selection. The opening demo does not implement this.

- Store only the active GPX and filename in IndexedDB. Load the timeline without
  waiting for iCloud or a location fix.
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

1. With an active ride and permission, request one fix when opening the timeline
   or returning to it in the foreground. Avoid continuous background tracking.
   Keep the plan and notes readable without a usable fix. Show the timestamp of
   the last known position.
2. Match the position to the track. Beyond the selected limit of 100, 250 or 500
   m, display straight-line distance and mark times as approximate.
3. Recalculate arrivals, time left and cut-off margins from the current time and
   position. Include the last speed entered for this ride and any stops still
   ahead. The rider can enter the overall or lap average from the bike computer.
4. An unplanned hour at a shop shifts the arrival by an hour if the position
   stays the same. Isolated fixes cannot establish past passage times or exact
   stop durations. Only show confirmed values as actuals.

**How precise does the speed need to be?** Divide distance left by average
speed. Over the last 2 km, 26 km/h takes about 4 min 37 s and 28 km/h takes 4
min 17 s. The difference is only 20 seconds. Over 50 km it grows to about 8 min
15 s. A rough speed often suffices for a nearby waypoint. Check later cut-offs
before a long stop.

If a stop is already under way, use its known departure target. Without a
confirmed start, offer a break from now. Never infer that the rider spent the
entire gap between two checks at the waypoint. See
[Breaks and reminders](#breaks-and-reminders).

### Optional alarms in Apple Clock

The wheels and quick choices prepare the desired time. Once installed, the
“GPeeks Alarm” shortcut should accept the time and create a regular alarm in
Apple Clock. The rider can set a second alarm a few minutes later. The PWA has
no alarm service of its own. Test the handoff from the installed web app to
Shortcuts on a real device.

### Later checks on iPhone

- Open a downloaded 4 MB GPX through Files in Airplane Mode. Repeat with a
  cloud-only file and check that the rider can retry after downloading it.
- For the optional offline copy, import a GPX from iCloud Drive. After the
  offline confirmation, enable Airplane Mode, restart the phone and launch from
  the Home Screen. The timeline, waypoints, notes and speed should load without
  choosing the file again.
- Edit the plan on the Mac. Keep the previous copy until the updated file opens
  successfully. Test cancellation, an invalid GPX and insufficient storage.
- Open with location permission disabled and check again after a long
  interruption. Verify that no passage times have been invented.
- Install the HTTPS version on the Home Screen. With the phone locked, test both
  reminders, Focus, a denied permission, loss of signal and early departure.
  Check that returning to the app restores the same break.
- Test the optional “GPeeks Alarm” shortcut from the installed PWA in Airplane
  Mode. Create two alarms five minutes apart and verify both in Clock.
  Requesting the handoff alone does not confirm an alarm.

### References

- [WebKit storage limits and eviction](https://webkit.org/blog/14403/updates-to-storage-policy/)
- [Apple on keeping files available offline on iPhone](https://support.apple.com/guide/iphone/iphe9aff429a/ios)
- [Apple on passing text to a shortcut](https://support.apple.com/guide/shortcuts/apd624386f42/ios)

## Breaks and reminders

A rider stopping for coffee should be able to put the phone away with one tap.
Keep the planned break attached to its waypoint. The primary action starts the
break. The alarm clock is an independent option for a nap.

### Recognising a waypoint

Use the order along the route to choose the next plausible waypoint. Measure the
direct distance to that point so a rider can reach a shop set back from the
road. Use the same arrival radius for ordinary waypoints and planned breaks.
Keep it independent of the distance used to declare the rider off track.

**Proposed field test** · Try a default arrival radius of 100 m and compare 50,
250 and 500 m. With a 100 m radius, keep the current waypoint active through
minor GPS changes. Look for a reliable fix beyond 150 m with progress on the
outgoing leg before declaring departure. Check accuracy, nearby waypoints,
hairpins and crossings. A rider on the return leg may be close to a different
checkpoint. A single nearby fix can offer a break without recording a stop. A
rider can also pass a waypoint between checks. In that case advance to the next
plausible leg without requiring a response.

The demo knows the simulated arrival and departure from the route clock. Its
offset slider tests track matching. The arrival radius still needs a field test
with real fixes.

### Starting and ending a break

| Situation | What the rider sees and does |
| -- | -- |
| Approaching | The compact striped header shows the planned duration and departure. Tap it for waypoint details. |
| At a planned stop | Keep the waypoint visible below the striped block. Show the planned duration, proposed departure and the smallest upcoming margin if under 20 minutes. Offer **Start break** and **Ride on**. Proximity alone schedules nothing. |
| Start break | Use the planned duration once, starting now. Store the start and target departure as absolute timestamps. Replace the offer with the departure time in large type, approximate whole minutes left and **End break**. No separate timer screen. |
| Ride on | Skip the planned delay and advance to the next waypoint. No reminders. Keep a grey, crossed-out record in the plan. |
| End break early | Keep elapsed time and remove the unused minutes from every later ETA. Clear pending reminders for this break. Update cut-off margins and daylight positions. |
| Planned end | Show the next waypoint and leg length in the reminder. In the demo the rider sets off. On a real ride the scheduled end alone cannot prove departure. If still stopped, continue moving the forecast forward with the clock. |
| Later check beyond the stop | Clear the offer or active break. Use the new position and current time. Preserve confirmed history and leave the actual stop duration unknown if the phone was closed. |

Keep both decisions large enough to tap with gloves. A scroll across the block
must never start a break. Make the departure time the most prominent number once
the rider starts. Keep seconds and ticking progress rings off the screen.

### Trying the simulation

Open [Break at CP 3](timeline.html#stop). At 02:10 the rider has reached
Mountain Hut. **Start break** runs the simulated ride clock for the planned 15
minutes at the selected playback speed. Hide the controls to watch the timeline.
At 1 min/s the two banners appear ten and fifteen seconds after starting. At
high speeds the second replaces the first quickly.

| Simulated time | Notification | Detail |
| -- | -- | -- |
| 02:20 | **5 minutes left** | CP 3 · Mountain Hut · Leave at 02:25 |
| 02:25 | **Break over** | Next waypoint CP 4 · Mountain Pass, 29 km |

The banners carry a simulation label and stay inside the page. Dismiss a banner
with ×. The timeline never asks for notification permission or sends a push. A
new scenario clears the previous reminders. A scenario that opens mid-break
assumes the rider already started it. Selecting a time inside a break with the
ride slider has the same effect. The scripted ride-through and short-stop
scenarios run without waiting for input.

### Optional Web Push for the PWA

On iPhone, plan for an HTTPS web app added to the Home Screen on iOS 16.4 or
later. Offer a separate **Break reminders** opt-in. Ask for permission only
following a deliberate tap. The local HTTP preview opened via QR code is for the
interaction design. See
[WebKit on iOS Web Push](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/)
and
[MDN on subscribing](https://developer.mozilla.org/en-US/docs/Web/API/PushManager/subscribe).

1. Keep the break usable offline and without permission. Save the break ID,
   waypoint, start, target departure and reminder state locally. Recompute the
   remaining time on return. Do not rely on a background JavaScript timer or
   continuous GPS.
2. With consent, register a push subscription. Have a server schedule two
   messages for this break ID at departure minus five minutes and at departure.
   Omit the first if it is already due. Use absolute times and deduplicate
   retries. Send only the fields needed for delivery. Keep GPS coordinates,
   notes and the GPX file on the device.
3. Confirm scheduling only after the server acknowledges it. Use a short expiry
   so a stale warning cannot sit in a delivery queue after the break. Show each
   received push immediately through the service worker. Review
   [Apple’s Web Push guide](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers)
   and the
   [Web Push expiry rules](https://www.rfc-editor.org/rfc/rfc8030.html#section-5.2).
4. On early departure or route replacement, cancel outstanding jobs by break ID.
   Retry cancellation after reconnection if still relevant. A message already
   sent may still arrive. Closing the timeline alone should leave the scheduled
   reminders intact.
5. Explain unavailable reminders briefly. A connection is needed to schedule and
   receive Web Push. Network delays, an offline device and Focus can prevent a
   timely alert. Notifications may appear on the Lock Screen or a paired Apple
   Watch. Keep the optional Clock shortcut for riders who need a wake-up alarm.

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

Tap your own round marker to open “Track distance limit” on or off the track.
That lets you lower a high limit at any time. Leave the text beside it free for
scrolling. The blue circle is 37 pt across and the orange one is 31 pt. Centre a
44 × 44 pt tap target on each. A tick marks the current limit. Tap 100 m
(default), 250 m or 500 m to apply the limit and close the picker. Dismissing it
keeps the current value.

**Round waypoint icon or note preview**

Both open the details. Leave the waypoint name and the rest of the row free for
scrolling. Discard a tap if the finger moves more than 8 px, if the view scrolls
more than 3 px or if the touch is cancelled.

**Details**

Keep the view type, route kilometre, name, distance and arrival or passage time
at the top. Below them, scroll the full note and any available data on the
cut-off, margin, planned and actual stop, departure, leg length, climb and
distance to the finish.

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

The speed after the @ and the “About … at Ø … km/h” line open the same field.
Before confirming, the rider sees the next arrival, remaining stops, finish time
and difference from the previous estimate. “Apply from here” sets the speed from
the current position. Reopening the panel shows the last confirmed value.
Closing discards only the pending edit.

The alarm icon stays available in the header. At a break it suggests the time
remaining until departure. The wheels and the 20, 30 and 40 minute buttons only
change the selection. “Set alarm” performs the action and closes the panel.
Alarms and break reminders are independent.

*In the mockup* · Break at CP 3 · Tight cut-off · 15 min late

### Simulation and iOS app

The timeline fills the browser window. Tap the floating sliders button to show
or hide the simulation. Drag it to move it, or focus it and use the arrow keys.
The demo remembers the relative position on this device. The panel follows the
button and stays inside the safe area. Tap outside or press Escape to dismiss
it. The timeline keeps its size and scroll position.

Play starts and pauses the ride. A green dot on the collapsed button means the
simulation is running. Closing the controls leaves playback unchanged. Each
second represents 1, 3, 12 or 30 minutes. Press Play again at the finish to
restart.

The upper slider shows the simulated time and distance and moves through ride
time. During a stop the clock advances while the distance stays fixed. Below it,
select a scenario and a simulated distance from the track between 0 and 600 m.
This lets you exceed even the highest limit of 500 m. Reset returns to 01:48 at
3 min/s.

The iOS design calls for reading a GPX file and locating the rider. The demo has
no map, live GPS or automatic stop detection.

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

Blend 7% of the status colour into the background. Overlay stripes at a CSS
angle of 130°, alternating 6 pt transparent with 2 pt of the status colour at 7%
opacity. Use blue for upcoming stops and grey for past stops.

| Position | Shape |
| -- | -- |
| Top of the active section | For a planned or ongoing stop, leave no margin on the left, top or right. Use a radius of 24 at the top right and 0 elsewhere. The compact version is at least 44 high. Keep the line at its usual x position. |
| In the active leg after departure | Use a separate grey block with four 11 pt corners. Replace the planned departure with the actual time. For a shorter stop, strike through the planned duration and add the actual duration. |
| Elsewhere in the list | Compact block with four 11 pt corners. Leave 4 above and below. Start at x = 66 and leave 8 on the right inside the content area. Use 9 vertical and 11 horizontal padding. |
| Skipped | Strike through the duration and show “Skipped”. Use a dashed grey outline. Remove the stripes. A tap still opens the waypoint details. |

*In the mockup* · Planned stop · Current stop · After departure

## Motion

**Layout and motion**

The route determines the order. Measured row heights determine screen positions.
A 30 km leg can occupy the same vertical space as a 15 km leg.

### A shared coordinate system

Sort the data from start to finish and display the rows in reverse order. In
SwiftUI use a vertical scroll view with stable waypoint IDs. Measure the
contents at their available width first. For each row store the icon centre and
diameter, top of the stop and text bounds in content coordinates.

Draw daylight, twilight and night first, followed by the active background and
stops, then the line, content and icons. Keep the location arrow in front.
Distances on the left and daylight times on the right share these measurements.
Decorative layers let touches pass through.

```text
Without a stop
centre = (lowerY + upperY) / 2
minimum distance between icon centres =
max(72, labelHeight + largerDiameter + 16)

With a stop at the lower waypoint
centre = (stopTop + upperIconBottom) / 2
clearance ≥ labelHeight + 16
```

Allow 20 pt of clearance instead of 16 immediately above an active destination
with no stop at its top. For a current stop, measure from the top of the large
striped area. For a compact stop, use the visible top edge, excluding its
margin. Show the label on the left only when at least 98% of it is visible.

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
   the new values from 36%. Limit the transition into a stop to 630 ms.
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

Colours from day to night. Reverse the order in the morning.

| Position | Light | Dark |
| -- | -- | -- |
| Day | #FFFFFF | #161719 |
| 12 pt | #FFF9EE | #1E1B1B |
| 30 pt | #FFF0D4 | #32251E |
| 48 pt | #FFE5BD | #493021 |
| 54 pt · 0% | #FFE3BF | #4C3021 |
| 10% | #FFE3C3 | #4B2F22 |
| 34% | #FCE2D2 | #422929 |
| 62% | #F4E4E6 | #322438 |
| 87% | #EDE8F3 | #261E31 |
| 100% | #EBE9F5 | #241D30 |

The first 54 pt transition from daylight to sunrise or sunset. Percentages then
mark the distance to the night boundary. The night background joins the two
twilight bands without rounded corners or a visible seam.

Interpolate each event in time between departure and the next arrival. During a
stop interpolate from the waypoint icon to the top of the stop block. On the
right place the icon below the time, omitting the event name. Keep at least 26
pt between labels. Move only the labels apart, equally in each direction, and
connect them with a dotted line.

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
             + time left in the current stop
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
average for the rest of the leg, or the next leg during a stop. Open the field
with the displayed value. The “Fuel stop” example starts with 28 km/h set at km
48.5.

Enter the moving average from the bike computer, excluding stopped time. Accept
a decimal comma or point, one decimal place and values from 0.1 to 99.9 km/h.
Each tap on plus or minus changes the speed by 0.5 km/h. Disable “Apply from
here” while the input is invalid.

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

Play the first three cases in the demo. Select “Start break” for the full stay.
The fourth is a calculation example for iOS. Count time saved by riding through
only once the rider passes the waypoint. Keep the planned stop visible as
skipped.

**On a real ride**, expect gaps between checks. Keep the active leg stable
through small GPS changes. A single fix near a waypoint cannot establish whether
the rider stopped or when a stop began. The track distance limit applies only to
track matching.

If the next reliable fix places the rider clearly beyond the waypoint on the
outgoing leg, show the next waypoint immediately. Recalculate from now and drop
the past stop from the forecast. Leave its duration unknown unless observed or
confirmed. Riders can put the phone away without starting a timer or confirming
a departure.

During a stop, count down the planned time left to zero. If the rider stays
longer, advance the forecast with the clock. During an unplanned halt between
waypoints, position and moving time left stay constant. Every elapsed minute
costs a minute of margin. Never add elapsed stopped time twice.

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
Mac. Add “tomorrow” or a day offset. Alarms use local device time.

The break block compares all upcoming cut-offs with the proposed departure. Show
the checkpoint and smallest margin if under 20 minutes. Recalculate after a
speed change or early departure. The separate nap example in the alarm panel
illustrates CP 4 only.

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
ActiveBreak     ID, waypoint, start, target departure, reminder state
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
foreground use. Keep the plan and notes readable without permission. Continuous
location with a locked screen would need a separate product decision and battery
tests on hardware.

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
The preview still lacks the map and GPX import.

### 6 · Setting an alarm in Apple Clock

Use two 24-hour time picker wheels. Each wheel measures 88 × 176 pt in the
preview, with a 40 pt selection row and 30 pt digits. Set hours and minutes
separately. Tapping “20 min” selects the current time plus 20 minutes. Set a
second alarm a few minutes later if needed.

The general alarm starts at 20 minutes. At a stop, suggest the remaining minutes
until the planned departure. Reopening the same alarm starts with the last
selection. A time already reached means the next day. On iOS check the device
date, time zone and next actual occurrence before confirming.

**Simulation** · Store the selection locally and prevent duplicates. A badge
shows the count. Use × to remove individual entries. Simulated alarms never
ring. Changing the scenario or jumping in time clears them.

**Preferred handoff** · The current design can call an installed shortcut. A
[Shortcuts URL](https://support.apple.com/guide/shortcuts/apd624386f42/ios)
sends the encoded time as text. Opening Shortcuts alone cannot confirm that an
alarm was created. Report “Alarm requested” and let the rider check in Clock.

```text
shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=20%3A36
```

#### Test the optional shortcut on your device

In Shortcuts, create “GPeeks Alarm”. Convert the incoming time to a date if
necessary and use “Create Alarm” in Clock. The shortcut runs on the device
displaying this page.

In the alarm panel, enable **Use device time and run “GPeeks Alarm” when I
confirm**. The wheels switch to device time and keep the selected duration. Only
“Set alarm” requests the shortcut. The ride stays simulated.

**App-specific alarm option** ·
[AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
supports authorisation and scheduling for an app’s own alarms. Treat this as a
separate option. Do not promise that those alarms will appear in the user’s
personal Clock list.

## Test cases

The scenarios load fixed points on the 312 km example ride. Use the same values
to check the iOS view.

Follow a case link or select a scenario in the simulation panel. Press Play to
see the ride progress. Switching cases clears simulated alarms and manual speed
entries. Leave the device handoff in the alarm panel off for these tests.

### Position, display and notes

| Load case | Expected result |
| -- | -- |
| [Fuel stop](timeline.html#fuel) | The rider has covered 48.5 of 312 km. Tap the bottom left for 263.5 km left. Switch the right side independently between ETA and time left. Tap the petrol station icon for a distance of 70 km. |
| [Long note](timeline.html#fuel) | Tap the two lines at Forest Spring. Scroll through several screens of text. The name stays fixed. Closing restores the same viewport. A swipe opens no panel. |
| [Start](timeline.html#start) | The start is at the bottom. The active section has a square bottom edge. The line ends inside the start icon. |
| [40% left](timeline.html#approach) | About two fifths of the line lie above the arrow. Press Play. The number stays in place as the marker moves towards the hut. |
| [Mountain Pass](timeline.html#swipe) | The arrow glows gold on passage. Old Bridge becomes the next waypoint. Free scrolling preserves the viewport. “Find me” returns to the active leg. |
| [Finish](timeline.html#finish) | The top edge is square. At 312 km a tick and “Finished!” appear. The simulation ends. Time and distance left are zero. |

### Stops, speed and alarms

| Load case | Expected result |
| -- | -- |
| [Before the inn](timeline.html#before-inn) | Striped header with no outside margin. A 30 minute stop and departure at 20:19. The 33.5 label sits above the stop towards the petrol station. |
| [Arrive at the inn](timeline.html#arrival) | At 19:49 offer a 30 minute break. Ride on to remove the full delay or start the break and leave at 20:19. |
| [At the inn](timeline.html#inn) | At 19:53 the break has 26 minutes left. The clock suggests 20:19. End the break now to save 26 minutes and cancel both reminders. |
| [Back on the bike](timeline.html#departed) | The petrol station is 15.6 km ahead. The inn is 17.9 km behind. The grey stop inside the blue section has four rounded corners. |
| [Ride through](timeline.html#through) | Skip the 15 minute stop at CP 3. Arrival at the pass is 04:00 with a 40 minute margin. Finish at 08:40. |
| [Short stop](timeline.html#short) | Five minutes at CP 3 give a 35 minute margin at the pass. Finish at 08:45. |
| [Break at CP 3](timeline.html#stop) | Start at 02:10. Check the banners at 02:20 and 02:25. The pass has a 25 minute margin. Finish at 08:55. Ride on instead to finish at 08:40. |
| [Five minutes left](timeline.html#reminder) | The first banner is visible. End the break immediately to save five minutes. No second banner should appear. |
| [30 → 28 → 30 km/h](timeline.html#ride) | At km 189.6 tap the speed at the top and apply 30. Move the time slider to Mountain Pass and apply 28, then set 30 again at Old Bridge. Finish at 06:35. Each edit preserves the current time, position and previous passages. |
| [Two alarms](timeline.html#alarms) | At 20:36 tap the clock, choose 20 min and confirm. Reopen and turn the wheels to 21:01. Expect entries for 20:56 and 21:01. Prevent duplicates. |
| [Nap](timeline.html#ride) | From the clock open “Try a nap at CP 3”. Allow 20 minutes of sleep and 5 minutes to get ready. Departure is 02:35 with a 15 minute margin at the pass. This replaces the planned stop in the calculation. |

### Track distance and daylight

| Load case | Expected result |
| -- | -- |
| [Limit](timeline.html#edge) | At the exact limit the rider is on track. With the default limit set the offset to 101 m. An orange warning and direct distance appear. At 100 m the display returns to 6.4 km along the track and ETA without “≈”. |
| [Off track](timeline.html#away) | With the default limit, Mountain Hut is 5.7 km away in a straight line at an offset of 240 m. Arrival ≈ 02:10, cut-off 03:00 and ETA ≈ 08:55. Press Play to move the arrow and reduce the direct distance. |
| [Change limit](timeline.html#away) | Start with the 100 m limit. Tap the text, then the orange marker. Only the marker opens the choices. Choose 500 m. At a distance of 240 m the warning disappears immediately. Tap the blue arrow and select 100 m again. The warning returns at the same position. At the exact limit the rider is still on track. |
| [Return](timeline.html#back) | After an eight minute delay, the hut has a 42 minute margin. Finish at 09:03. |
| [Tight cut-off](timeline.html#tight) | Five minutes of margin at the pass. Orange text without a capsule. |
| [15 min late](timeline.html#late) | The arrival at 04:55 is after the 04:40 cut-off at the pass. “15 min late” appears in an orange capsule. Check the details too. |
| [Evening](timeline.html#sunset) | Sunset at 23:15, nightfall at 23:45. Icons sit below the times with a dotted line between them. |
| [Morning](timeline.html#preview) | At 03:40 it is still dark before the pass. Dawn starts at 04:48, Old Bridge is at 05:08 and sunrise at 05:18. Daylight appears behind the waypoints. |

### Additional device checks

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
