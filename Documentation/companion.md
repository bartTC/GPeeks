# GPeeks Companion

GPeeks Companion shows how far you have to ride to the next waypoint, when you
should arrive and how much time you have before a cut-off.

## Open a ride

Tap **Open GPX** on your phone and choose a file. Companion keeps one ride on
the device. Open it again to resume, even offline. **Replace GPX** replaces the
saved ride and its progress. The original file stays in Files.

Allow location access to follow your ride. Companion checks your position while
the app is visible and asks for a fresh position when you return. You can still
read the plan without location access.

## Read the timeline

Tap **Open timeline**. Start is at the bottom and finish at the top. The
highlighted section shows your next waypoint and the distance left to it. The
numbers on the left show the full distance between waypoints. Scroll ahead and
tap **Find me** to return to your position.

- Tap a waypoint symbol to read the full note, planned break and cut-off. Tap
  the filename for notes about the whole ride.
- Tap the speed beside the filename to enter the moving average from your bike
  computer. **Apply from here** updates the remaining ride. Planned stops ahead
  count towards your arrival time.
- Tap the distance at the bottom to see how far you have left. Tap **ETA** to
  switch between your finish time and the time remaining.

### What do the sun and moon symbols mean?

Read the right edge of the timeline **from bottom to top**. The lower horizontal
line marks where civil twilight begins on your ride. The upper line marks where
it ends. The dotted line connects the two marks along the stretch where the
background changes colour.

![Evening twilight from sunset at 21:21 to nightfall at 22:09. Morning twilight from dawn at 04:22 to sunrise at 05:08.](companion-twilight.svg)

- **Sunset** (sun with a down arrow) marks the start of evening twilight as the
  sun slips below the horizon.
- **Nightfall** (crescent moon and star) marks the end of evening twilight and
  the start of night.
- **Dawn** (sun with rays and no arrow) marks the start of morning twilight. The
  sun is still below the horizon.
- **Sunrise** (sun with an up arrow) ends morning twilight as the sun appears
  above the horizon.

The dots have no fixed time value. To see how long twilight lasts, read the
times just outside the two marks. In the evening example, the sun sets at
**21:21** and night begins at **22:09**, giving you **48 minutes** of twilight.

## When does the next leg start?

Imagine you stop at a café just past a checkpoint. Your phone first puts you 48
m beyond the checkpoint, then 53 m, then 47 m. You have stayed at the same
table. Should the timeline move on?

Companion uses two distances. The **arrival radius** decides when you have
reached the waypoint. The **departure buffer** adds a little distance on the way
out. Once you have arrived, you stay at that waypoint on the timeline until you
ride beyond the radius plus the buffer.

### The same ride with and without a buffer

For this example, set **Arrival radius** to 50 m on a straight road. Compare two
departure buffers below. The **0 m** column is hypothetical. The smallest buffer
you can select is 25 m. **+50 m** is the default.

| GPS | 0 m | +50 m |
| -- | -- | -- |
| 80 m before | En route | En route |
| 45 m before | Reached | Reached |
| 48 m past | Reached | Reached |
| 53 m past | Next leg | Reached |
| 47 m past | Next leg | Reached |
| 102 m past | Next leg | Next leg |

The important reading is **53 m past**. Without a buffer, that one reading would
advance the timeline. The next reading at 47 m would leave you on the next leg
because passing a waypoint is a one-way change.

The buffer moves the departure boundary to 100 m. A jump from 98 m to 103 m
could still advance the timeline. The benefit is that small movements around the
arrival radius no longer count as departures. Using separate thresholds for
entering and leaving is called *hysteresis*.

On a bend, Companion checks both the straight-line distance from the waypoint
and how far you have ridden along the route beyond it. Both must exceed the
departure distance. Riding 100 m along a hairpin can still leave you close to
the café.

## When does the next waypoint turn gold?

The arrow that marks you on the timeline is blue. As the next waypoint comes
near, the arrow and the waypoint's symbol turn gold together, little by little:

- The glow begins about **five minutes** before your expected arrival there.
  Companion takes the time from your moving average when you have entered one,
  and from the estimate of the ride otherwise. Going by time means the glow
  starts later when you walk and earlier when you speed downhill, and the same
  on a 10 km leg as on a 200 km one.
- It is full once you are within the **arrival radius**, including at a waypoint
  with a planned break.
- It stays gold while you are at the waypoint. When the next leg starts, the
  arrow and the waypoint you left fade back to blue.

On a straight road at 30 km/h with the default arrival radius of 100 m:

| Distance to the waypoint | Time left | Colour |
| -- | -- | -- |
| 3 km | 6 min | Blue |
| 2.5 km | 5 min | Begins to glow |
| 1.25 km | 2.5 min | About half gold |
| 100 m | 12 s | Gold |

If the whole leg takes less than five minutes, the glow begins as soon as the
leg starts. Without a time estimate, the waypoint turns gold when you reach the
arrival radius.

## Adjust the distances

Open **Settings** or tap your position arrow on the timeline. These settings
carry over to the next ride. **Reset distances** restores the defaults below.

| Setting and default | What it controls |
| -- | -- |
| **Track distance limit** (100 m) | How far you can stray from the route before **Off track** appears. |
| **Arrival radius** (100 m) | How close you need to be to reach any waypoint. |
| **Departure buffer** (+50 m) | How far beyond the arrival radius you must ride to start the next leg. |
| **GPS accuracy** (50 m) | How much uncertainty Companion accepts from your phone before keeping your last reliable position. |

All waypoints use the same radius. With the defaults, you arrive within 100 m
and move on once you are more than 150 m past the point. Reducing the **Arrival
radius** to 50 m brings that distance down to 100 m.

**Off track** means the orange distance is a straight line to the next waypoint.
Times marked ≈ are approximate. If the phone cannot get a reliable position,
check the message above the timeline.

## Take a break

The striped area to the right of a waypoint shows your planned break and
expected departure. You can ride straight through or stay as long as you like.
Companion may first see you several minutes after you arrive, so it never starts
a countdown. Once you ride on, the forecast drops any unused break time. The
planned duration stays visible in grey.

If the entire twilight passes during a break, a narrow striped line marks where
day turns to night or night turns to day. When you ride through twilight, the
colours change gradually between the two times on the right.

### Check your iPhone shortcut

Open **Settings → Alarm shortcut**. The guide keeps the test, setup and manual
instructions on one page. If you are new to Shortcuts, start with **Create
GPeeks Alarm**.

1. **Test the shortcut.** Tap **Set test alarm** to request a real alarm ten
   minutes from now. Compare the time in Clock with the time on the page. Delete
   the test alarm before it rings. Tap **Yes, it worked** to return to Settings.
2. **Create GPeeks Alarm.** Tap **Copy prompt**, then **Create shortcut**. Paste
   the text into the description field and save as **GPeeks Alarm**.
3. **Set up manually or repair.** If there is no description field, add the
   three actions listed on the page. To check a shortcut you already have, tap
   **Open existing shortcut** and compare its actions with the list.

After creating or repairing the shortcut, tap **Back to test** to check it.

### Choose a wake-up time

Tap the break duration or the alarm icon on the timeline. The middle button uses
the planned duration or **Default alarm duration** from Settings. Each button
sets a time relative to now. If you have already spent 10 minutes of a 30-minute
break at the café, choose 20 minutes.

Before you tap **Set alarm**, check the tightest upcoming cut-off. Tap the
summary to compare **Current ETA** and **With alarm**. A later checkpoint may
leave you less time than the next one. After setting the alarm, check the time
and switch in Clock.
