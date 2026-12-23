# GPeeks Companion

A standalone, portrait-first web app for opening a GPX file on a phone. It keeps
one ride on the device and resumes it on launch. See the
[original concept](CONCEPT.md) for design notes. The planned production origin
is `https://compagnion.gpeeks.app/`. The built app also works under a
subdirectory.

See the [Companion guide](../Documentation/companion.md) for the timeline,
distance settings and alarms.

## Run Companion

From the repository root, use Node.js 22.23.4 or newer, npm and Just. The first
build installs the locked dependencies. After a lockfile change run `npm ci` in
`Companion/`.

| Command | Where to test | Position |
| -- | -- | -- |
| `just companion` | [Local app](http://localhost:8766/) | Device GPS |
| `just companion sim` | [Local simulator](http://localhost:8767/sim/) | Simulated GPS |
| `just companion ngrok` | Temporary HTTPS link | Device GPS |
| `just companion ngrok sim` | Temporary HTTPS link | Simulated GPS |

Use the printed URL if the preferred port is busy. For a phone on the same
network, scan the LAN QR code. Plain HTTP on a phone supports the simulator and
layout checks. For live GPS, installation and offline updates on a phone, use
the HTTPS link. Install and configure the ngrok CLI first. Scan the new QR code
each time, continue through the ngrok welcome page if shown, and keep the link
private. Anyone with it can load this build, including any browser Maps token
configured for that build. The tunnel forwards only to the loopback preview. The
LAN and tunnel addresses have separate saved rides.

All four commands build before serving. Changes to source, public assets,
environment files or Vite configuration trigger a rebuild. A failed build leaves
the previous preview available. Reload the simulator or tap **Update available**
in the PWA to pick up changes. The address and QR stay valid for the session.
Ctrl+C stops the preview, watcher and any tunnel.

## Simulator

Tap **Open timeline**. The purple pill starts at the bottom right and can be
dragged anywhere. It holds play and pause, the simulated time and the sliders
button that opens the settings. The sample,
`Fixtures/waypoints/evening-ride.gpx`, starts paused at its planned start: 140
km from 17:00 into the night, with no planned stops.

- **Start** defaults to the planned start in the file or the time of opening.
  Until you edit **Current Time**, changing **Start** shifts the entire ride.
  Moving time follows the forecast. Without a cycling estimate, set the average
  in the active leg before playing or scrubbing. A speed change applies from
  that position. Only breaks taken add time.
- **Current Time** pauses playback and sets the clock at the current position.
  Once set, it stays fixed when you edit **Start**. Both fields keep their
  calendar day. They can be equal. An edit that puts **Current Time** before
  **Start** shows an error and restores the previous value. After riding or
  taking a break across midnight, **Current Time** edits the new day. **Play**
  and **Next** continue from the new time. **Reset** clears the manual time.
- **Play** runs the clock at 1×, 10×, 60× or 300× and moves the rider to where
  that time takes it. Closing the settings keeps playback running. Closing the
  timeline or hiding the page pauses it.
- **Break** takes a break of the chosen length where the rider is: the clock
  moves on, the rider stays. Dragging back before it undoes it.
- Drag the distance slider or tap **Next** to pause and jump; the clock goes
  with it. Seek backwards to revisit a waypoint.
- Choose **On track**, **Off track** or **No GPS**. Set the accuracy separately
  to test the warning banner. The simulated coordinates use the same route
  matching as a real ride.
- **Replace GPX** on the dashboard loads a file in memory. **Reset** returns to
  the initial position on the loaded ride. Reload to restore the sample.

## Build for distribution

`just companion-build` writes the installable app to `Companion/dist/`.
`just companion-build sim` writes the standalone simulator to
`Companion/dist-demo/`. Neither command starts a server or deploys anything. The
Companion Wrangler configuration serves only `dist/`.

Vite selects `#ride-runtime` at build time. The ordinary build uses
`src/lib/device.ts` and the simulator uses `src/simulator/demo.ts`. URL
parameters do not switch modes. The simulator skips device location, permission
checks, saved rides, stored preferences and updates. It uses its own optional
Apple Maps token. Alarms are preview only. Its controller and sample GPX stay
out of the device build.

## Source layout

Vite builds a static Svelte 5 app. Keep the application code in strict
TypeScript. The service worker runs directly in the browser.

- **src/components/** holds the Svelte screens and controls. The timeline
  composes Waypoint, Break and LocationBanner. The speed, break and alarm
  pickers share NumberWheel.
- **src/state/** owns the active ride, location access, settings, release checks
  and displayed values. The timeline controller measures the rendered rows to
  position the rider and keep the scroll anchor stable. Keep the full GPX
  geometry out of reactive proxies.
- **src/lib/** contains the GPX parser, distance and time calculations, GPS
  matching, storage and map renderers. The same code runs with either runtime.
- **src/simulator/** supplies a simulated clock, GPS fixes and the playback
  controls for the demo build.

oxfmt formats the code, TypeScript, Svelte, CSS, HTML and JSON, with the options
in the repository's `.oxfmtrc.json`. The pre-commit hook runs it on every
commit, and `just format-companion` runs it over all files. The options keep
markup whitespace as written (`htmlWhitespaceSensitivity: strict`): a space
between two elements is visible, and a formatter must not add or remove one. The
website is not formatted by it yet, because oxfmt's Astro printer still breaks
lines between inline elements, which puts a visible space there.

## Styles

Write styles in plain CSS. The design has its own sizes, weights and colours,
and the timeline and the maps need CSS of their own in any case. A utility
framework would only add a second way to say the same thing.

- Keep the rules of a component in its `<style>` block. Svelte scopes them to
  the component, and `npm run check` fails on a selector that matches nothing.
- Keep what several components share in `src/app.css`: the colour tokens, the
  touch targets, the defaults for buttons, dialogs and headings, and the shared
  classes `.round`, `.capsule`, `.primary`, `.sheet`, `.menu`, `.map-sheet` and
  `.speed-picker`. A rule needed by a second component moves there instead of
  being copied, such as the late pill, the break stripes and the eyebrow label.
- Take colours from the tokens. Define each with `light-dark()` so it serves
  both appearances. A literal colour used in two places becomes a token.
- Use `:global()` only for elements the component does not render itself: the
  drawing and pins that `lib/map.ts` creates, or a child that looks different in
  one place, such as the first row of `#leg-focus` or `#passed`. The component
  that owns the place holds the rule.
- Name a class after what the element is, such as `.waypoint-pin`, not after how
  it looks.
- Use width media queries for narrow phones and the `phone` size container for
  short screens on the dashboard.
- Stop movement when the rider prefers reduced motion, in CSS transitions and in
  animations started from script.

## Comments in code

Give every module, exported function, class, type and component a doc comment.
Write it for an experienced developer who is new to the code.

- Start with one sentence on what it is for. After an empty line, explain in
  prose what is not obvious from the code: units, edge cases, what is saved and
  what is not, side effects, and why it works this way. Name the Mac source file
  when a number or rule has to match the Mac app, such as `GPX.swift` or
  `RideModel.swift`.
- Use `/** … */` in TypeScript and JavaScript, in plain prose without `@param`,
  `@returns` or `@throws`. The types are in the code. Say in the text when a
  function throws and why.
- Put an `<!-- @component … -->` block at the top of each Svelte component. Its
  exported methods get `/** … */` like any function.
- When a file starts with an export, give it a `//` header. A leading `/** … */`
  would document that declaration instead of the file.
- A comment above a declaration belongs in its doc comment. Do not stack a
  second comment on it. Inside a function, comment only a step whose reason is
  not obvious.
- One line is enough for a small helper.
- Write in English with the spelling the code uses, such as metres and colour.
- Keep comments true. A change in behaviour updates its comment in the same
  commit.

Comments must not change the build. The minifier removes them from the bundles,
so avoid `/*!`, `@license` and `@preserve`, which it keeps. `src/sw.js` is
copied as it is and the build fills in its placeholders by their first match.
Put its comments below the constants and never name a placeholder in them. A
test reads the first line of the built worker as its cache version.

## Bundles and icons

Vite bundles the app and its styles with content hashes. The service worker
hashes the final output, including the icons, before installing a new version.

`Companion/public/` links to the website's 180 × 180 Apple touch icon, SVG and
ICO favicons, and to the original contour artwork. Vite copies these as regular
files into the build. The manifest references the 192 × 192 and 512 × 512 PNG
icons in the same folder.

## Dashboard and appearance

The empty screen offers **Open GPX**. Once a ride is loaded, the dashboard shows
its title (falling back to the filename), planned start in the file's time zone,
distance, ascent and visible waypoint count. The elevation profile is omitted on
short screens and when the file has no usable elevations. **Replace GPX** opens
the same file picker.

Tap **Waypoints** to open the list or **Open timeline** to follow the ride. Tap
a waypoint pin in either view to open details. See [Design](DESIGN.md) for touch
targets and spacing.

The gear opens **Settings**. Under **Appearance**, **Auto** follows the system
by default. **Dark** and **Light** override the system setting. The app
remembers the selection locally when browser storage is available. For a loaded
ride, Settings also shows location access.

**Settings** also controls the track limit, waypoint radius and maximum GPS
uncertainty. Changes apply immediately to a fresh fix and persist locally across
rides. **Reset distances** restores 100 m for the track limit and waypoint
radius and 50 m for GPS accuracy. Companion retains the saved radius and ignores
any previously saved departure buffer.

The version status stays at the bottom of the screen before and after opening a
ride. The short Git revision identifies the running version. Double-tap **You
are on the latest version** to force a reload. Tap **Update available** once to
install the new version and restore the saved ride. An unsaved ride requires
confirmation before leaving the page.

## Timeline

The ride runs upwards from start to finish. Before the first fix, **Route plan**
shows the first leg. A saved position can resume the ride while GPS gets a fresh
fix. The rider pin moves within the active leg. Scroll to inspect another part
of the ride and tap **Find me** to return. The rider pin is a passive marker.
Adjust distance limits in **Settings** on the dashboard. Off track, the orange
pin shows the direct distance to the target. Approximate times carry an ≈.

The timeline scrolls behind the top safe area. The top-right capsule opens
**Ride notes** with the full filename when the ride has notes. Otherwise it
opens **Alarm** directly. **More** always offers **Map** and **Back to
dashboard** and includes **Alarm** only when notes occupy the left button.

Tap the estimate in the active leg to preview a new moving average in steps of
0.1 km/h or 0.1 mph. **Apply from here** changes the remaining ride from the
current position, or from the start before the first fix. The finish waypoint
shows the expected arrival. Without a start time or a fix, only durations are
available.

A striped area beside the waypoint shows the planned break and expected
departure. Tap it to open the waypoint details. The rider follows the same pins
and arrival rules at every waypoint. After departure the duration stays visible
in grey as a plan. The forecast drops any unused time. No timer starts on
arrival.

The timeline shows daylight, twilight and night. Above the rider it uses the
forecast, including upcoming stops. Below the rider it uses the times recorded
along the route since the ride was opened. Those distances and times stay in
memory only. Going back in the simulator discards later positions. The earliest
known colour extends to the bottom. Dawn, sunrise, sunset and nightfall keep
their time labels as the rider passes them. When a whole twilight falls during a
stop, a narrow striped line marks the change at that location.

The cycling estimate distributes travel time kilometre by kilometre, including
after a speed change. The app checks the same solar elevation thresholds as the
Mac at intervals of up to five minutes. Times are approximate. Before the first
fix, the preview uses the planned start and the file's daylight setting.

### Smoothness in Safari

As of December 2026 the glide to the next leg is smooth in Chrome but can
stutter in Safari, more on some routes than on others. The time goes into
Safari's compositing, not into the page.

- **Restart Safari before judging.** A Safari session that has run for long,
  with many reloads from `just companion sim`, stutters by itself and looks like
  a regression.
- **The tests cannot show it.** Headless WebKit has no GPU compositing. There
  the glide runs at 60 frames a second, and the work per fix, the number of
  elements and the number of animations stay flat over 30 waypoints and after
  eight loaded files. Numbers from the tests are no proof of smoothness in
  Safari.
- **Measure in the Web Inspector.** In Timelines, the Composite row is what
  stutters, with steps of 100 ms and more. Switch off the Screenshots timeline
  first, as it costs time itself.
- **The simulator exaggerates.** It sends a fix every 120 ms, about eight times
  as often as the GPS of a phone, so any cost per fix shows more.
- **Tried and dropped.** Filling the gap in the line while rows glide, keeping a
  glide running through fixes that move no row, sliding the rider by additive
  animations, and gliding only the rows in sight. Chrome stayed smooth, Safari
  did not get smoother.
- **Known cost left.** The full-screen timeline inherits the blurred
  `dialog::backdrop` from `src/app.css`, so Safari blurs the live dashboard
  under it at every fix.

## Alarms and cut-offs

In Settings, **Alarm shortcut** offers a real test alarm ten minutes ahead on
iPhone. Check the time in Clock and delete the test alarm. Only a rider’s
confirmation marks the shortcut ready. If the test fails or the shortcut is
missing, the guide offers a prompt, manual creation or a check of the existing
actions. See
[Check your iPhone shortcut](../Documentation/companion.md#check-your-iphone-shortcut).

The timeline alarm opens at the current time plus **Default alarm duration**
(initially 20 minutes). Reopening it within two minutes recalls the last
timeline request if it is still ahead. The waypoint shortcut opens the same
sheet at the saved departure, converted to device time. It appears only when the
next occurrence of that local minute matches the departure.

The 10, 20 and 30 minute buttons always count from now. The interval in the
header counts down to the selected time. Only **Set alarm** sends the selected
time to Shortcuts. The simulator uses **Current Time** and disables the handoff.

The cut-off comparison belongs to **Planned break**. Both forecasts start at the
same position and time. The second uses the selected total duration in place of
the saved one. At a reached stop only the remaining wait counts. Neither turning
the wheels nor requesting an alarm changes the saved ride.

## Ride map

The dashboard shows a read-only route preview marked **GPX Loaded**. Tap
**Waypoints** to list all visible points from finish to start. Each row shows
the distance from the start and any cut-off. A striped band above the waypoint
name shows its planned break duration. Editing a break updates that row. The
distance stays fixed as the rider moves. Points at the same distance keep
separate rows. Points without a track position appear under **Off track**. Tap
the dot to open details.

The waypoint heading gives the distance along the route from the current
position, or from the start before the first fix. The details show the note,
planned break and timing. Opening details uses the latest forecast for upcoming
points and the original plan otherwise. Approximate times carry an ≈. The clock
uses the ride's start offset when available. Times on the current or following
day show “Today” or “Tomorrow” in that same offset.

The map, list and timeline share `WaypointDetails.svelte`. The duration field
edits the
[planned break](../Documentation/companion.md#changing-a-planned-break). An edit
refreshes the session plan and the forecast from the current position. Taps pass
through the rider marker to the waypoint pin underneath. On arrival the waypoint
name also opens the sheet. A tap outside dismisses one layer at a time.

Open **More → Map** from the timeline. The timeline stays open underneath. The
button at the top right returns to it. Tap a waypoint symbol to open the same
details and break controls as on the timeline. The dashboard lists waypoints
that share a position separately.

The first view fits the track, visible waypoints and any current GPS fix.
Reopening the map during the ride keeps its zoom and centres it on the latest
reliable fix. Without a fix the previous view stays in place until one arrives
or the rider interacts with the map. Further fixes move only the blue dot. **Fit
route** frames the track and waypoints. **Show my location** includes the rider
as well. The dashboard always fits the track alone and shows no markers.

The green **Start** marker uses the first track coordinate. A flag gives a
waypoint's cut-off weekday and time in the planned start's UTC offset, or the
cut-off's own offset when the ride has no start time. A dark badge gives the
number of the stage that ends there. As in the Mac app, the first stage starts
at distance zero. Count visible on-track stage ends in order, skipping any less
than 50 metres beyond the last boundary. The cut-off and stage number are
independent.

Both renderers use the same local SVG symbols for all 14 waypoint kinds. Offline
or without a Maps token, the map draws each GPX segment separately without a
basemap. Drag to pan and use + and − to zoom. The waypoint menu offers Google
Maps (coordinates) on every device. On iOS, iPadOS and macOS it also offers
Apple Maps (name and coordinates). Only following a link sends those details.

To add Apple's online basemap, set a
[MapKit JS token](https://developer.apple.com/documentation/mapkitjs/creating-a-maps-token)
in the environment or in `Companion/.env.local` before starting Vite or
building. See `.env.example` for the two settings.

- `GPEEKS_MAPKIT_TOKEN` applies to the installable app. Restrict the production
  token to `compagnion.gpeeks.app`.
- `GPEEKS_SIM_MAPKIT_TOKEN` applies to the simulator. Leaving it empty keeps the
  GPX drawing even when the device build has a token.

Each JavaScript bundle exposes its configured browser token. Keep signing keys
out of the build. With a loaded ride, a token and a network connection, the
dashboard loads MapKit JS. Opening the map from the timeline reuses that
instance. The offline package excludes Apple's scripts and imagery.

## Tests

The tests are written with [Vitest](https://vitest.dev) in `tests/`. Run
`just companion-test setup` once to install the WebKit build that Playwright
drives. Python remains only for the tests of the preview server in
`Tools/companion-preview.py`.

- `tests/build.test.ts` checks what `vite build` writes: the package, the cache
  version, the icons and the simulator's separation from the app.
- `tests/unit/` runs pure functions of `src/lib` in Node, without a build or a
  browser: so far the sun along the timeline, against times from NOAA's Solar
  Calculator.
- `tests/app/` drives the built app in WebKit: imports, maps, location
  permissions, rotation, offline startup and updates. Each run builds the test
  releases once (`tests/support/releases.ts`); each test file serves them on
  loopback from a server of its own (`tests/support/server.ts`), and each test
  gets a fresh phone-sized browser context (`tests/support/companion.ts`). A
  test fails when a page raised an uncaught error.

The recipes:

- `just companion-test` runs the static checks and every test.
- `just companion-test fast` runs the Svelte and TypeScript checks, the build
  tests, the unit tests and the preview server tests, without launching a
  browser. Run `npm run check` in `Companion/` for the static checks alone.
- `just companion-test browser` runs the app tests. Add a file or `-t` with a
  part of a test name to run a subset, such as `-t location`.
- `just companion-test watch` runs Vitest in watch mode, with the same filters.
  A change in `src` or `public` builds the test releases again and reruns.
- `just companion-test parity` runs the GPX tests of the app suite and hands the
  planned times to the Mac fixture suite, both against the same
  [expected results](../Tests/GPXFixtures.json).

### GPX parity

Both suites check every GPX file in [Fixtures](../Fixtures/README.md) except the
optional `large/` examples. When adding a file in `Fixtures/make.py`, work out
its expected result by hand and add it to the shared JSON file. Both suites
check for missing or stale entries.

The shared checks cover import success, point and waypoint counts, segment
lengths in points, total distance and elevation availability. Selected files
also specify ascent, descent, waypoint kinds and positions in kilometres. Both
suites use a 250 m waypoint limit for this comparison. The Mac also checks
specific errors. A single point counts on both platforms but cannot replace a
ride in the Companion.

The [known Mac issue](../Documentation/known-issues.md) with
`files/prefixed-namespace.gpx` is tracked in the Swift test. WebKit must read
that file successfully.

## Ride model

`readGPX(file)` decodes the file and `parseGPX(xml)` reads its
[GPX fields and GPeeks extensions](../Documentation/file-format.md). The active
ride is available in `currentRide` after import or restore. Its name, notes,
plan, points, waypoints and legs are available without reopening the file.

- Track points take precedence over a planning route. Each segment references
  the same points as the flat list. Distances accumulate in metres, with no
  distance added between segments. As on the Mac, the height calculation skips
  missing values and counts a change of at least 3 m from the last accepted
  height. Check `hasElevation` before displaying ascent or descent.
- Saved waypoints use the nearest recorded point, with the first match winning
  on repeated stretches. The default limit of 1,000 m matches the Mac and is
  independent of live GPS. A waypoint beyond the limit has `distance: null`.
  Only distinct, visible positions along the track split it into legs. Hidden,
  coincident and distant waypoints stay in the model.
- Leg bounds `from` and `to` are distances from the start in metres.
  `sectionStats(points, from, to)` uses the nearest samples for elevation.
  Planned waypoint stops are seconds. Start and cut-off strings retain their
  time zone offsets. Unreadable dates are kept separately. Missing equipment and
  speed settings stay unset.

## Display units

**Settings → Units** defaults to **Metric** (km, m, km/h). **Imperial** uses
miles, feet and mph. The dashboard rounds distances from 100 km or 100 mi to
whole units. Short distances below one kilometre or mile use metres or feet.
Elevation, GPS accuracy and waypoint radii use metres or feet at all distances.
The device locale controls decimal and grouping separators independently. The
app saves the choice locally. The simulator keeps it for the page session.

The GPX, saved speeds, GPS thresholds and forecast stay metric. One mile is
1,609.344 m and one foot is 0.3048 m. A changed speed on the mph wheels converts
to the nearest 0.1 km/h for both preview and storage. Confirming the current
speed preserves its original value, since two different metric speeds can round
to the same tenth of a mile per hour.

## Cycling times

Opening a valid ride starts a new in-memory `RideSession`. The app exports it as
`currentSession`. All calculations use metres, km/h for entered speeds, Unix
seconds for clocks and seconds for durations. Round only for display.

- `session.plan` requires power, mass, bike type and at least two elevations. As
  in the Mac [cycling model](../Documentation/time-estimate.md), the estimate
  accounts for slope, power, fatigue, downhill limits and regular pauses.
  Surface is unknown in the Companion. Without a start, elapsed times are
  available but clock times and margins are null. Without a usable height
  profile or for a non-cycling plan, enter a moving average to get an ETA.
- `session.forecast({distance, now})` predicts the remaining ride from a fix. An
  hour spent standing still costs an hour of margin. For a stop already reached,
  pass the last reliable `departure` if known. Only the wait still ahead counts.
  Without a departure, the estimate starts now and is marked approximate. The
  caller can also set `approximate` for an off-track fix.
- `session.applySpeed(28.5, {distance, now})` records a change from here. Pass
  `speed` or a proposed `departure` to `forecast` for a temporary preview. The
  ride average is route length divided by moving time, excluding pauses. A
  change multiplies each remaining stretch's moving time by the original
  whole-route average divided by the selected average. This preserves the
  profile and the regular pause allowance. Without a profile the rider's speed
  applies uniformly. Include stops strictly before each destination, including
  hidden stops. Waypoints at the same distance share an arrival time.
- Each result includes the next visible destination, waypoint times, finish and
  the smallest upcoming margin among visible checkpoints and the finish.
  Negative margins are late. The Companion marks a margin below 20 minutes as
  tight. The Mac uses its own warning threshold. The parity check compares
  numerical times and margins to within 0.01 seconds with no surface data.

The caller supplies position and time. The calculation assumes no past arrival
or stop duration from gaps between checks.

## One saved ride

The Companion keeps one local copy in IndexedDB for this site and app path. On
launch it reads the saved GPX again without waiting for a network connection or
location permission. There is no list of previous files.

- **Settings → Reset ride** starts a new session on the loaded GPX after
  confirmation. It clears the finish, position, visits and recorded times.
  Planned breaks and their edits stay in place. A manual average applies from
  distance zero. The GPX start time and cut-offs keep their original dates.
- Reset assigns the file and session a new shared id in one transaction so
  earlier tabs cannot restore the old progress. The new session waits for
  **Enable** in the timeline or **Use live location** in Settings, even after a
  reload. This prevents a fix at the finish from ending the new ride. The
  simulator can place the rider at the start immediately.
- Opening any valid file, even one with the same name, replaces the GPX bytes,
  filename and ride state in a single transaction. Cancelling, choosing an
  invalid file or running out of space during replacement leaves the previous
  ride intact. An old tab cannot write progress to a replacement ride.
- The small session record stores the last confirmed speed change and one route
  position with its timestamp, target and break context. Break edits are saved
  in seconds by waypoint id. A zero overrides an imported stop. Restore edits
  before the first forecast and the saved position. No raw location fixes or GPS
  history are saved. Ordinary progress is written at most once every 15 seconds.
  A change of waypoint, arrival, departure, finish or hiding the page also saves
  progress.
- Show the last position and its time until a fresh fix arrives. Resume a saved
  ride when the browser reports a grant. If it reports `prompt` or cannot report
  permissions, retry only when this ride already received location data. The
  browser may ask again if the grant expired. A blocked request clears the retry
  flag. An explicit stop or a finished ride prevents automatic requests.
- Store a `liveLocation` flag for this decision. A reset sets `awaitingStart`
  until the rider enables live location. Even a low-accuracy reading can confirm
  access without changing progress. For older rides, use a valid saved position
  as evidence of previous access.
- If storage is unavailable, the first ride can still open for this window only.
  If the saved file disappears or is damaged, use Open GPX again. Keep the
  original downloaded in Files. The local copy never changes the original and
  refreshes only when you open it again.

## Position and location quality

File selection works without location permission. The opening screen checks
permission without asking for coordinates. Before a ride is open, a manual check
reports accuracy and discards the coordinates. Selecting a valid GPX starts live
location and lets the browser ask for permission. Replacing the GPX clears the
old position and starts a fresh watch with the existing permission. A blocked
permission or an insecure preview leaves the route plan available. **Settings →
Live location → Stop live location** applies across files. Tap **Enable** in the
timeline banner to turn it back on. **Show steps** gives device-specific
instructions if access is blocked. An insecure preview, weak GPS and missing
fixes share this banner. It clears with a reliable fix, including off-track
fixes.

- Only one watch runs, while the app is visible. Hiding or leaving the page
  clears the watch. Returning requests a fresh fix. Replacing the ride, stopping
  live location, losing permission or finishing ends the watch. Callbacks from
  an older watch cannot advance the current ride.
- The
  [browser's accuracy radius](https://www.w3.org/TR/geolocation/#latitude-longitude-and-accuracy-attributes)
  is in metres. For field testing, fixes over 50 m accuracy radius by default or
  over 30 seconds old cannot change progress. Missing coordinates, an ambiguous
  match, timeout and denied access are separate states. The last usable route
  distance and its time stay available after a restart. No location history or
  raw GPS coordinates are stored.
- `RidePosition` checks the nearest track distance before resolving crossings.
  Beyond the track limit, show **Off track**, direct distance to the target and
  approximate times, even when several legs are equally near. In a tie, retain
  previous progress and the target. A first estimate is provisional. Within the
  limit, use recent progress and direction to resolve crossings. Only report an
  unclear position if several legs remain plausible there. Returning to the
  track after a gap can skip multiple waypoints.
- `setLimits` applies the track limit, waypoint radius and maximum GPS
  uncertainty to the next fix. The outer boundary is the waypoint radius plus
  half of it, capped at 50 m extra. Beyond it in both direct and along-route
  distance, riding back reopens the approach and riding on confirms passage. See
  [Approaching and leaving a waypoint](../Documentation/companion.md#approaching-and-leaving-a-waypoint).
- `currentPosition.forecast(now)` from `src/state/location.svelte.ts` uses Unix
  seconds. A planned break retains its last estimated departure when available,
  even after turning back and approaching the same stop again. An unknown
  arrival never starts a countdown.

On an iPhone, test on HTTPS with Precise Location both on and off. Check denied
access, a locked screen, a return after passing a waypoint and an out-and-back
road. The automated WebKit tests simulate these inputs.

## Offline and updates

Publish the contents of `Companion/dist/` together over HTTPS at a dedicated
origin or under a directory ending in a slash. Serve `sw.js` as JavaScript and
allow revalidation. Avoid rewriting or transforming the built files. Their
contents determine the cache version and integrity values.

The worker installs the full app in a versioned cache. A failed download or
mismatched asset leaves the working version active. The app checks at launch, on
return to the foreground and when connectivity returns. A complete update waits
until the rider taps the update button or all previous pages close. Only the
page requesting activation reloads automatically.

On plain HTTP over the LAN there is no worker. The preview checks the build ID
in fresh HTML before reloading. The ID covers the assets and worker source so
two builds from the same commit can still differ. The development server uses
Vite hot reload.

“Route available offline” appears only after the GPX transaction commits and the
active worker confirms it has all the app assets. The Companion requests
persistent storage if supported. The operating system or the rider can clear
site data.

For an iPhone check, open the HTTPS URL in Safari and add it to the Home Screen.
Launch it once online, allow the cache to finish, then quit and reopen in
Airplane Mode. Verify that the route and notes are available. Cancel a file
selection and try a malformed file. The previous ride should survive both.
Choose another file, restart and verify that only the second route returns.
