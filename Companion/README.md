# GPeeks Companion

Companion is a Svelte 5 app built with Vite and strict TypeScript. The phone app
and the simulator share the [ride calculations](../Documentation/companion.md)
and [interface](DESIGN.md).

## Run Companion

Use Node.js 22.23.4 or newer, npm, [just](https://just.systems) 1.60 or later
and [just-more](https://pypi.org/project/just-more/). See the
[setup instructions](../CONTRIBUTING.md#setting-up). Run commands from the
repository root. The first build installs dependencies. After a lockfile change,
run `npm ci --prefix Companion`.

```sh
just companion         # list commands and arguments
just companion run     # http://localhost:8766/
just companion sim     # http://localhost:8767/sim/
just companion fonts   # http://localhost:8768/sim/fonts.html
```

[Just/Justfile.companion](../Just/Justfile.companion) defines the commands and
their help. `just companion`, `just companion help` and `just companion --help`
print the same menu. Use `just companion help preview` to see only the preview
commands. The existing recipes `companion-build`, `companion-test`,
`companion-screenshots` and `format-companion` remain available for scripts.

[The preview server](tools/preview.ts) serves the last successful build and
rebuilds on changes. Use the printed URL if the port is busy. Ctrl+C stops the
watcher, server and any tunnel.

For layout checks on a phone, use the LAN address. On macOS, Swift also draws a
QR code. For GPS and offline tests, configure the ngrok CLI and run
`just companion ngrok` for HTTPS. Add `sim` for the simulator. Keep the link and
QR code private. Anyone with them can load the build and its Maps token.

### Simulator

The simulator starts with
[evening-ride.gpx](../Fixtures/waypoints/evening-ride.gpx). Playback and seeking
feed simulated times and GPS fixes through the real route matcher. Use it to
reproduce waypoint arrivals, poor accuracy or a lost signal. Replacement files
and settings last until reload. Test permissions, persistence, alarms and
service worker updates in the device build.

The purple panel shows the simulated speed or pace and Companion's moving
average. Select the pencil to try a different speed. **Sync with App** follows
Companion's average again. Both changes apply from the current position, so
seeking back still shows the earlier speed and time.

Without an average in Companion, playback defaults to 25 km/h for cycling, 4.5
km/h for hiking or 6:00 min/km for running. **Use default** restores that value.
These speeds drive the simulated GPS and clock only. The forecast stays empty
until Companion has an average.

### Font sizes

`just companion fonts` opens the simulator with separate sliders for labels such
as waypoint names, time labels and arrival times. Each name follows the size for
upcoming, active or past waypoints as the ride advances.

Search by screen, label or text such as **Back to dashboard**. Matching groups
open automatically. **Menus and pop-ups** includes the three-dot **More** menu,
the position menu and the map links. **Waypoint details** includes the margin,
the planned break label and the button beside it. Filtering keeps all edits,
including those outside the results.

The sliders show pixels at the default 16 px root size. The starting values
follow the type scale. Some sizes, such as the dashboard figures, adjust to the
available space. **Show defaults** switches between the original and edited
sizes without restarting the ride. **Copy CSS** copies only the changed rules in
rem. **Reset all** and reloading clear the edits.

### MapKit

Both builds draw GPX tracks without credentials. To offer the Apple Maps switch
in Settings for the full map, set `GPEEKS_MAPKIT_TOKEN` for the device build or
`GPEEKS_SIM_MAPKIT_TOKEN` for the simulator in `Companion/.env.local` before
building. See [.env.example](.env.example). Each bundle exposes its browser
token. Restrict it to the intended domain and keep signing keys out of the
build.

## Source layout

**Path in `Companion/`**

: **Responsibility**

`src/components/`

: Svelte screens and controls

`src/state/`

: Ride state, location, settings and displayed values. Keep full GPX geometry
out of reactive proxies.

`src/lib/`

: GPX parsing, forecasts, GPS matching, storage and maps

`src/simulator/`

: Simulated clock, positions and playback controls

Run `just companion format` to format the code with oxfmt.

### Styles

Keep scoped CSS in the component and shared rules in `src/app.css`. Reserve
`:global()` for elements outside the component's markup, such as map pins
created by script. See [Styling conventions](DESIGN.md#styling-conventions).

### Comments in code

Document modules, exports and components where the name and types don't say
enough. Explain units, side effects, errors and edge cases. Name the matching
Swift file for shared rules. Use `/** … */` for TypeScript and JavaScript and
`<!-- @component … -->` for Svelte components. Use a `//` module header when the
first declaration is an export. Avoid `/*!`, `@license` and `@preserve` in
source comments because the minifier keeps them.

### Display units

Keep stored values and calculations metric. Convert at the display boundary in
[numbers.ts](src/lib/numbers.ts). Round edited mph values to 0.1 km/h. Preserve
the original speed when the displayed value is unchanged to avoid rounding
twice.

### One saved ride

Replace the GPX and session together in one IndexedDB transaction. Check the
ride ID before writing progress so an older tab cannot overwrite a replacement.
See [Storage and recovery](../Documentation/companion-data.md).

## Build for distribution

| Command                    | Runtime selected by [Vite](vite.config.js) | Output                 |
| -------------------------- | ------------------------------------------ | ---------------------- |
| `just companion build`     | `src/lib/device.ts`                        | `Companion/dist/`      |
| `just companion build sim` | `src/simulator/demo.ts`                    | `Companion/dist-demo/` |

The [deployment configuration](wrangler.jsonc) serves only the device build.
Vite resolves `#ride-runtime` at build time and copies the
[shared icons and contour lines](../Shared/README.md) linked from `public/` into
the build.

### Build watch paths

Use these paths to trigger a build when a file changes. Each path starts at the
repository root. A trailing `/*` includes all subdirectories. No exclusions are
needed. Changes confined to `Shared/Mac/` skip this build.

```text
Companion/*
Shared/Artwork/*
Shared/Icons/*
```

Only the simulator uses the demo route in `Fixtures/`, so changing the route
does not trigger a device build.

### Offline and updates

Serve the complete device build over HTTPS at the origin root or a path ending
in `/`. Allow revalidation of `sw.js` and preserve the built files byte for
byte. The worker verifies each asset before replacing the cache. In
[src/sw.js](src/sw.js), keep comments below the constants and avoid repeating
placeholders. The build replaces the first occurrence of each placeholder.

## Tests

```sh
just companion test fast     # static checks, builds, unit and preview tests
just companion test setup    # install Playwright WebKit once
just companion test browser  # run the built app in WebKit
just companion test watch    # rerun affected tests while editing
just companion test          # static checks and all Vitest tests
just gpx parity              # compare Companion with the Mac app, on a Mac
```

GitHub runs the suite on Linux. WebKit differs slightly between Linux and macOS,
e.g. in the comma of a British date. Tests have to pass on both. The test of the
QR code needs Swift and runs only on a Mac, so GitHub skips it.

Put calculation tests in `tests/unit/` and browser scenarios in `tests/app/`.
Filter browser or watch runs by file or name, e.g.
`just companion test browser -t location`. For device checks, see
[Design checks](DESIGN.md#checks).

### Screenshots

`just companion screenshots` takes a picture of every screen and state of
Companion and opens a page with all of them, to look through after a change to
the interface. Each is taken in WebKit, light and dark, at the size and pixel
density of an iPhone Pro. The names of devices and scenes can be given in any
order:

```sh
just companion screenshots              # every scene on an iPhone Pro
just companion screenshots se           # iPhone SE, also pro and pro-max
just companion screenshots se timeline  # only scenes with this word in the name
just companion screenshots stage        # waypoints from a bare name to everything
```

Each device has its own folder in `Companion/screenshots/`, which git ignores.
The page shows the devices that have pictures. A picture is what the app opened
from the Home Screen shows, without the bars of Safari. The lightbox adds the
status bar of iOS above it.

The scenes are listed in
[companion-screenshots.mjs](../Tools/companion-screenshots.mjs). Each can name a
text that has to be on the screen. The run fails when a scene no longer reaches
its state.

### GPX parity

`just gpx parity` checks that the Mac app and Companion come to the same result
for every file in [Fixtures](../Fixtures/README.md). It has three steps, which
`just gpx parity swift`, `just gpx parity companion` and
`just gpx parity compare` run singly:

1. **swift**: the Mac app
   ([ParityReportTests](../Tests/GPeeksTests/ParityReportTests.swift)) reads the
   fixtures and writes `swift.json`. It also saves those with surface matches
   again.
2. **companion**: Companion ([report.test.ts](tests/parity/report.test.ts))
   reads the same fixtures in WebKit and writes `companion.json`.
3. **compare**: [compare.test.ts](tests/parity/compare.test.ts) compares the two
   reports. Then Companion opens the files saved by the Mac app offline and has
   to find the same surface and moving time.

The reports are written anew by each run, to `Companion/parity-report/`. Both
apps have to refuse the same files and agree on the sport, the surface and the
waypoints in their order: name, kind, symbol, note, coordinates, elevation,
stop, cut-off, whether one is hidden and whether a stage ends there. Positions
along the track may differ by less than 0.01 m. Moving times every 50 m and at
the finish, total elapsed time, waypoint arrivals and cut-off margins must agree
within 0.01 seconds. Both use the same initial settings for missing fields and
only the surface matches saved in each file. Files the Mac app is known to
misread are left out.

On GitHub, [Test Parity](../.github/workflows/test-parity.yml) runs each step as
a job of its own.

Parity does not say whether a result is right. Both apps check their imports
against [shared expectations](../Tests/GPXFixtures.json) in their own tests. The
[timing cases](../Fixtures/README.md#time-estimates-on-foot) pair hikes and runs
on the same terrain. [The WebKit tests](tests/app/timing.test.ts) check their
times independently, including the 60% fatigue floor and cut-offs across
midnight.

For new fixtures, edit `Fixtures/make.py`, run `just gpx generate` and calculate
the expected values by hand.
