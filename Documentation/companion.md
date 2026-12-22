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

## Approaching and leaving a waypoint

Companion takes the visible waypoints in their order along the track, followed
by the finish. A waypoint on the far side of a bend can be closer than the next
one in that order. The order decides which waypoint to test.

Two radii govern the change from one leg to the next. At the inner radius the
waypoint counts as reached. It stays reached up to and including the outer
radius, in either direction. With the defaults, on a straight road in metres:

```text
                 -150 -100         0        +100 +150
                   │    │          │          │    │
Enter Reached           ├──────────●──────────┤
Stay Reached       ├───────────────●───────────────┤
              ← Approach again              Next leg →
```

The dot is the waypoint. Distances before it are negative, those past it
positive. At −120 m on the first approach there are 120 m left. A rider who gets
to −98 m and turns back to −120 m has reached the waypoint and is still there as
far as Companion is concerned. The same holds for a stationary receiver whose
GPS readings move between the two positions.

### The two radii

The inner radius is **Waypoint radius** in [Settings](#adjust-the-distances).
The difference between the two radii is the buffer. Companion calculates it in
metres:

```text
buffer       = min(waypoint radius / 2, 50 m)
outer radius = waypoint radius + buffer
```

| Waypoint radius | Buffer | Outer radius |
| -- | -- | -- |
| 50 m | 25 m | 75 m |
| 100 m (default) | 50 m | 150 m |
| 250 m | 50 m | 300 m |
| 500 m | 50 m | 550 m |

Keeping the previous state between the two radii is called *hysteresis*. It
keeps small changes in the GPS position from repeatedly registering an arrival
and a departure. The 50 m limit bounds the extra distance on a large radius. The
accuracy reported by the phone determines whether a reading is usable and plays
no part in the size of the buffer.

### Matching a position to a waypoint

A waypoint has coordinates of its own and a distance along the track. On import,
Companion assigns it the distance of the nearest recorded track point, taking
the first on a tie. The distance from the waypoint to that point is its
**offset**. A shop 60 m down a side road can therefore have the same distance
along the track as the junction.

For each usable GPS position Companion measures:

- **Direct distance** from the GPS coordinates to the waypoint coordinates.
- **Progress** along the track, the distance from the start to the matched
  position less the distance from the start to the waypoint.

Arrival requires a position on the route and both of these conditions:

```text
direct distance ≤ waypoint radius
|progress|      ≤ waypoint radius + offset
```

For the shop, a radius of 100 m allows 160 m along the track on either side of
the junction. The rider still has to be within 100 m of the shop itself. On a
winding road, passing within sight of the shop a kilometre before the junction
does not count as arrival.

### When does the next leg start?

Companion counts a rider as having left a waypoint only when both distances
exceed the outer radius. On a hairpin, a rider 200 m past the waypoint along the
track can still be only 80 m from it in a straight line. With the defaults the
waypoint stays **Reached**, even at exactly 150 m in either measure.

Once both distances exceed the outer radius, the position along the track
decides what happens next.

- **Past the waypoint** (progress > +150 m by default), the next leg begins.
- **Back on the approach** (progress < −150 m), the same waypoint is ahead
  again. Reaching it a second time takes another reading within the inner
  radius.

On the straight road above, in the order of the GPS readings:

| Progress | State | Distance left to this waypoint |
| -- | -- | -- |
| −120 m | Approaching | 120 m |
| −98 m | Reached | 0 m |
| −120 m | Reached | 0 m |
| −150 m | Reached | 0 m |
| −160 m | Approaching again | 160 m |
| −120 m | Approaching | 120 m |
| −100 m | Reached | 0 m |
| +150 m | Reached | 0 m |
| +151 m | Passed | — |

Passage is final. Riding back after +151 m in this example leaves the next
waypoint as the target. A gap in GPS readings can take the rider past several
waypoints without a reading inside any of their radii. Companion applies the
same forward test to each in turn. At the finish, arrival ends the ride.

### GPS readings at crossings and off the track

Companion projects the GPS position onto the lines between consecutive track
points, leaving gaps between track segments. At a crossing it considers matches
within the reported accuracy of the nearest match, up to 25 m extra. Recent
progress and the direction of travel help separate the legs. If the remaining
matches are more than 50 m apart along the track, the position is ambiguous.

An ambiguous position, a reading over 30 seconds old or one over the **GPS
accuracy** limit leaves the last usable position in place. Beyond the **Track
distance limit**, Companion shows a direct distance to the waypoint. A first
off-track estimate is provisional. An off-track reading cannot confirm arrival
or passage.

### Planned stops on a second approach

A [planned stop](#take-a-break) affects the [time estimate](time-estimate.md).
The two radii are the same with or without a stop. At arrival Companion keeps
the last departure time estimated on the approach. Turning back beyond the outer
radius and approaching the same stop again gives:

```text
remaining stop = max(0, saved departure − estimated arrival on return)
```

With a departure of 15:05, a return at 14:55 adds ten minutes to the times
farther along the route. A return at 15:10 adds none. If the first reading was
already at the stop, there may be no departure time to use. The forecast then
adds no wait and is marked approximate.

### Code reference

In `Companion/src/lib/`, `track.ts` places the waypoints on the track.
`project`, `departureRadius` and `RidePosition.update` in `position.ts` match
the GPS position and decide arrival and passage. `forecast.ts` accounts for the
remaining stop.

## When does the next waypoint turn gold?

The arrow that marks you on the timeline is blue. As the next waypoint comes
near, the arrow and the waypoint's symbol turn gold together, little by little:

- The glow begins about **five minutes** before your expected arrival there.
  Companion takes the time from your moving average when you have entered one,
  and from the estimate of the ride otherwise. Going by time means the glow
  starts later when you walk and earlier when you speed downhill, and the same
  on a 10 km leg as on a 200 km one.
- It is full once you are within the **Waypoint radius**, including at a
  waypoint with a planned break.
- It stays gold while the waypoint shows **Reached**. When the next leg starts,
  the arrow and the waypoint you left fade back to blue.

On a straight road at 30 km/h with the default waypoint radius of 100 m:

| Distance to the waypoint | Time left | Colour |
| -- | -- | -- |
| 3 km | 6 min | Blue |
| 2.5 km | 5 min | Begins to glow |
| 1.25 km | 2.5 min | About half gold |
| 100 m | 12 s | Gold |

If the whole leg takes less than five minutes, the glow begins as soon as the
leg starts. Without a time estimate, the waypoint turns gold when you reach the
waypoint radius.

## Adjust the distances

Open **Settings** or tap your position arrow on the timeline. These settings
carry over to the next ride. **Reset distances** restores the defaults below.

| Setting and default | What it controls |
| -- | -- |
| **Track distance limit** (100 m) | How far you can stray from the route before **Off track** appears. |
| **Waypoint radius** (100 m) | How close you need to be to reach a waypoint. Companion calculates the outer boundary automatically. |
| **GPS accuracy** (50 m) | How much uncertainty Companion accepts from your phone before keeping your last reliable position. |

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
