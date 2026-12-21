# GPeeks Companion

A standalone, portrait-first web app for opening a GPX file on a phone. It keeps
one ride on the device and resumes it on launch. See the
[original concept](CONCEPT.md) for design notes. The planned production origin
is `https://compagnion.gpeeks.app/`. The built app also works under a
subdirectory.

See the [Companion guide](../Documentation/companion.md) for the timeline,
distance settings and alarms.

## Run locally

Use Node.js 22.23.4 or newer and npm. The Companion recipes install the locked
dependencies on first use. Run `npm ci` in `Companion/` after a lockfile change.

From the repository root, run `just companion`. Open the printed localhost
address on the Mac. On the same network, scan the QR code with an iPhone to try
the layout and file picker. Location and offline installation require a trusted
HTTPS origin on the phone. The local HTTP address on the LAN is for previewing
the interface.

- `just companion-ngrok` builds the app and runs a temporary HTTPS tunnel using
  your configured ngrok CLI. Scan the new QR code in Safari, continue through
  the ngrok welcome page if shown, then open a GPX and tap **Enable** on the
  timeline. Keep the QR code private. Anyone with the link can load this build,
  including its browser Maps token. The preview serves only `Companion/dist/` on
  loopback. A scan sets a cookie for this run. Press Ctrl+C to stop. Use
  `just companion-build` in another terminal for changes. The phone keeps
  separate rides for the LAN and ngrok addresses.
- `just companion-dev` runs Vite with hot reload on port 8767. On macOS the
  terminal shows one iPhone QR code for the first Wi-Fi or Ethernet address. If
  the port is busy, the code uses the port Vite actually picked. The development
  server skips service worker registration. Use `just companion` on port 8766
  for the installable version and QR code.
- `just companion-build` builds the static site in `Companion/dist/`. Run it
  again after editing `Companion/src/`. A running `just companion` server picks
  up the new bundle names without a restart.

## Website demo build

Run `just companion-build-demo` to build a standalone sample in
`Companion/dist-demo/`. Serve that directory separately from the installed app
and outside its service worker scope. The build reuses the dashboard, timeline,
route preview and forecasts. It starts paused on the existing
`Fixtures/waypoints/cutoffs-and-stops.gpx` ride, 10 km before Lunch. A page
reload restores the starting scene.

Vite selects `#ride-runtime` at build time. The ordinary build uses
`src/device.js` and the demo uses `src/demo.js`. URL parameters do not switch
modes. The demo skips device location, permission checks, saved rides, stored
preferences, updates and the Apple Maps token. Local changes last only for the
current document.

- Use `clock.now()` for Unix seconds, `clock.at(deadline, callback)` for a
  deadline and `clock.onTick(callback)` to refresh a forecast. Both
  subscriptions return a cancellation function. Keep animation, network and
  gesture timing on the browser clock.
- `locationSource` supplies permission status and a geolocation source. Browser
  position timestamps are in milliseconds. Both builds use the same position
  checks, track matching and forecast logic.
- A future controller inside the demo can call `demoRide.advance(seconds)`,
  `demoRide.fix({ latitude, longitude, accuracy })` and `demoRide.fail()`.
  Advance time and send fresh fixes together during playback. Advancing without
  fixes deliberately ages the last position. These functions are internal module
  exports. There is no public controller or iframe messaging yet.

## Bundles and icons

Vite bundles JavaScript and CSS with content hashes. Tailwind supplies layout
utilities alongside the existing app styles. Alpine handles the file picker and
dialog controls. htmx loads the location help from a local HTML fragment. All
three work offline. The service worker hashes the final output, including the
fragment and icons, before installing a new version.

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

The gear opens **Settings**. Appearance follows the system by default. Choosing
Light or Dark overrides the system setting and is remembered locally when
browser storage is available. For a loaded ride, Settings also shows location
access.

**Settings** also controls the track limit, arrival radius, break radius,
departure buffer and maximum GPS uncertainty. Changes apply immediately to a
fresh fix and persist locally across rides. **Reset distances** restores 100 m
for all three radii, 50 m for the departure buffer and 50 m for GPS accuracy.

The version status stays at the bottom of the screen before and after opening a
ride. The short Git revision identifies the running version. Double-tap **You
are on the latest version** to force a reload. Tap **Update available** once to
install the new version and restore the saved ride. An unsaved ride requires
confirmation before leaving the page.

## Timeline

The ride runs upwards from start to finish. Before the first fix, **Route plan**
shows the first leg. A saved position can resume the ride while GPS gets a fresh
fix. The rider pin moves within the active leg. Scroll to inspect another part
of the ride and tap **Find me** to return. Tap the rider pin to adjust distance
settings. Off track, the orange pin shows the direct distance to the target.
Approximate times carry an ≈.

Tap the filename for ride notes. Tap the speed or the estimate to preview a new
moving average in 0.5 km/h steps. **Apply from here** changes the remaining ride
from the current position, or from the start before the first fix. The footer
switches between progress and distance left, and between finish time and time
left. Without a start time or a fix, only durations are available.

Striped breaks show planned stops. Entering the break radius shows the planned
duration. Riding beyond the departure buffer advances the leg automatically.
Past planned times remain labelled as plans. No timer starts on arrival.

Unless the file disables daylight, the right edge marks dusk and dawn when a
clock forecast is available. The background follows the route forecast,
including time spent at stops. It uses the Mac solar elevation thresholds and
samples about every five minutes, interpolating distance between visible
waypoints. Daylight times are approximate.

## Alarms and cut-offs

In Settings, **Alarm shortcut** offers a real test alarm ten minutes ahead on
iPhone. Check the time in Clock and delete the test alarm. Only a rider’s
confirmation marks the shortcut ready. If the test fails or the shortcut is
missing, the guide offers a prompt, manual creation or a check of the existing
actions. See
[Check your iPhone shortcut](../Documentation/companion.md#check-your-iphone-shortcut).

Tap the alarm icon in the timeline header, the duration on a break stripe or
**Set alarm** at a stop. The middle preset uses the planned break or the default
from Settings (initially 20 minutes). The two other choices scale with that
duration. Set the time using the wheels or a preset, then tap **Set alarm** to
hand off to Shortcuts. Reopen within two minutes to adjust the last requested
time for a second alarm. The demo only previews the selection.

The summary shows the tightest upcoming cut-off, including the finish. Tap it to
compare **Current ETA** and **With alarm** for all upcoming waypoints. The
preview replaces any remaining wait at the current stop with the time until the
alarm. It leaves later stops and the ride forecast unchanged. Orange choices
leave no margin or miss a deadline.

## Ride map

The dashboard shows a read-only route preview under **Loaded GPX**. Tap
**Waypoints** to list all visible points, including overlapping ones and those
off the track. Tap a numbered marker for notes, leg distance, ascent, planned
break and timing. Opening details uses the latest forecast for upcoming points
and the original plan otherwise. Approximate times carry an ≈. The clock uses
the ride's start offset when available.

The full-screen map is currently unlinked. Both renderers use the same local SVG
symbols and light and dark colours for all 14 waypoint kinds. The numbered list
remains available. A blue dot shows a fresh GPS fix from the existing ride
watch. Use the location arrow to fit the route and your position together. New
fixes move the dot without changing the map view. The dashboard fits only the
route and shows no markers.

The **Route only** view works offline and without a Maps token. It draws each
GPX segment separately. Drag to pan, use + and − to zoom and tap the top-right
button to fit the route again. **Open in Apple Maps** sends the selected name
and coordinates to Apple when tapped.

To add Apple's online basemap, set `GPEEKS_MAPKIT_TOKEN` to a
[MapKit JS token](https://developer.apple.com/documentation/mapkitjs/creating-a-maps-token)
in the environment or in `Companion/.env.local` before starting Vite or
building. See `.env.example`. Restrict the production token to
`compagnion.gpeeks.app`. The JavaScript bundle exposes this public token to
browsers. Keep signing keys out of the build. An online dashboard with a loaded
ride and a token loads MapKit JS. Expanding the card reuses that map. The
offline package excludes Apple's scripts and imagery.

## Tests

Run `just companion-test-setup` once to install the WebKit build used by
Playwright. Only the browser tests use these dependencies. Each run builds a
temporary copy of the app and serves it on loopback.

- `just companion-test` runs both the fast tests and the WebKit suite.
- `just companion-test-fast` checks the package, cache version, icons and
  preview server without launching a browser.
- `just companion-test-browser` exercises imports, maps, location permissions,
  rotation, offline startup and updates. Use `-k location` to run a subset.
- `just companion-parity` runs the Mac fixture suite and the WebKit import check
  against the same [expected results](../Tests/GPXFixtures.json).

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
  speed settings stay unset until a forecast supplies defaults.

## Cycling times

Opening a valid ride starts a new in-memory `RideSession`. The app exports it as
`currentSession`. All calculations use metres, km/h for entered speeds, Unix
seconds for clocks and seconds for durations. Round only for display.

- `session.plan` uses the GPX settings and the Mac factory defaults for missing
  values. As in the Mac [cycling model](../Documentation/time-estimate.md), the
  estimate accounts for slope, power, fatigue, downhill limits and regular
  pauses. Surface is unknown in the Companion. Without a start, elapsed times
  are available but clock times and margins are null. Without a usable height
  profile or for a non-cycling plan, enter a moving average to get an ETA.
- `session.forecast({distance, now})` predicts the remaining ride from a fix. An
  hour spent standing still costs an hour of margin. For a stop already reached,
  pass the last reliable `departure` if known. Only the wait still ahead counts.
  Without a departure, the estimate starts now and is marked approximate. The
  caller can also set `approximate` for an off-track fix.
- `session.applySpeed(28.5, {distance, now})` records a change from here. Pass
  `speed` or a proposed `departure` to `forecast` for a temporary preview.
  Manual speeds replace the profile and regular pause allowance. Both modes
  include planned stops strictly before each destination, including hidden
  stops. Waypoints at the same distance share an arrival time.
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

- Opening any valid file, even one with the same name, replaces the GPX bytes,
  filename and ride state in a single transaction. Cancelling, choosing an
  invalid file or running out of space during replacement leaves the previous
  ride intact. An old tab cannot write progress to a replacement ride.
- The small session record stores the last confirmed speed change and one route
  position with its timestamp, target and break context. No raw location fixes
  or GPS history are saved. Ordinary progress is written at most once every 15
  seconds. A change of waypoint, arrival, departure, finish or hiding the page
  also saves progress.
- Show the last position and its time until a fresh fix arrives. Resume a saved
  ride when the browser reports a grant. If it reports `prompt` or cannot report
  permissions, retry only when this ride already received location data. The
  browser may ask again if the grant expired. A blocked request clears the retry
  flag. An explicit stop or a finished ride prevents automatic requests.
- Store only a `liveLocation` flag for this decision. Even a low-accuracy
  reading can confirm access without changing progress. For older rides, use a
  valid saved position as evidence of previous access.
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
- `setLimits` sets the track, arrival and break radii (100 m each) and departure
  buffer (50 m) for the next fix. Arrival uses direct distance. Departure
  requires forward progress beyond the radius plus buffer. The stored GPX
  waypoint placement limit is independent of these four values.
- `currentPosition.forecast(now)` from `location.js` uses Unix seconds. A
  planned break retains its last estimated departure when available. An unknown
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
