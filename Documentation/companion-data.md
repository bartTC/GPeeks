# Local storage, offline use and external services

Companion keeps one ride on the device. Opening the ride offline requires two
independent pieces of data, the saved GPX file and a complete local copy of the
application. On each load Companion rebuilds the surface of each stretch from
the [saved GPX matches](file-format.md#saved-surface). Apple's background map is
separate.

## Data on the device

| Storage                                 | Contents                                                                                                | Lifetime                                       |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| IndexedDB, the browser's local database | GPX bytes, filename, ride identifier, local edits and session state                                     | One ride per site and application path         |
| Browser local storage                   | Display units, Apple Maps preference, GPS limits, default alarm duration and shortcut test confirmation | Shared across rides on the same origin         |
| Service worker cache                    | Versioned application files                                                                             | Replaced when a complete update becomes active |
| Session memory                          | Parsed track, calculated times and distance samples used for daylight                                   | Rebuilt when the application restarts          |

The saved session contains the last confirmed speed change, break edits by
waypoint, the position along the route, its time, the target and the state of
the current stop. It also records whether Companion has already asked for a
missing moving average. A zero duration overrides a stop in the GPX. The GPX
contains the coordinates of the planned route. Companion saves no history of raw
GPS readings.

Companion stores edits to the planned start, cut-offs, waypoint names and types,
and ride and waypoint notes separately from the original GPX bytes. Each edit
belongs to one import. A change takes effect after the local database confirms
the write. An older copy in another tab cannot overwrite a more recent edit.

The first unambiguous [on-track reading](companion-gps.md#off-track-positions)
starts saved progress. Earlier off-track readings supply distances only.
Ordinary progress is written at most once every 15 seconds. Arrival, departure,
a change of target, the finish and hiding the page also trigger a write. The
[forecast refresh](companion-timing.md) runs on a separate timer.

## Replacement, reset and recovery

A replacement clears the edits and writes the file and session in one database
transaction, even when the filename is unchanged. An invalid file or a failed
write leaves the previous ride intact. Without a previous ride, a storage
failure permits a session in memory only. The original file stays unchanged in
all cases.

The [compatibility check](companion.md#file-compatibility) works offline. If the
installed copy cannot read a saved plan, the GPX bytes and ride progress remain
in the database for a later version to reopen.

A reset keeps the file, local edits and planned breaks, applies the manual
average from distance zero and clears progress. The dates of the planned start
and cut-offs stay fixed. Both replacement and reset assign a new ride
identifier. A page still open on the previous identifier cannot overwrite the
new progress.

On restart Companion reads the [GPX](companion.md) again and applies the saved
edits before restoring the last position. The saved time distinguishes that
position from a fresh reading. The browser or operating system can remove site
data, including the saved ride.

## Offline availability and updates

A service worker caches the application files as a set. Installation checks each
file against the build's integrity value. An incomplete download leaves the
previous version active. **Route available offline** requires a committed ride
and confirmation from the active worker that all required files are present.

The application checks for updates at launch, on return to the foreground and
when connectivity returns. A new version waits for activation or for the last
page using the previous version to close. Activation removes obsolete caches for
that application path. It leaves the ride database in place.

## External services

Reading a GPX file, matching [positions](companion-gps.md), estimating
[moving times](companion-speed.md) and calculating daylight run on the device.
Companion has no server endpoint for uploading a ride or GPS history.

| Service                 | When used                                                           | Data involved                                                                                                                                                                                                      |
| ----------------------- | ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Companion host          | Initial load and update checks                                      | Application files and version information                                                                                                                                                                          |
| Browser Geolocation API | Live location while the page is visible                             | The device supplies coordinates, accuracy and time, and may supply heading and speed.                                                                                                                              |
| Apple MapKit JS         | Full map open online with Apple Maps enabled and a configured token | The page loads Apple's script from `cdn.apple-mapkit.com`. The library running in the browser receives route, waypoint and rider coordinates. Apple receives the IP address and requests for the visible map area. |
| Google Maps             | Following a waypoint link to `www.google.com/maps/search/`          | Latitude and longitude                                                                                                                                                                                             |
| Apple Maps              | Following a waypoint link to `maps.apple.com` on Apple devices      | Waypoint name, latitude and longitude                                                                                                                                                                              |
| Apple Shortcuts         | An [alarm request](companion-alarms.md) on iPhone                   | Shortcut name and local time                                                                                                                                                                                       |

Apple Maps is off by default. Companion always draws the dashboard preview
locally. It also draws the full map locally when Apple Maps is off, the device
is offline or no token is configured. The drawing preserves gaps between GPX
segments. External waypoint links work independently of the Apple Maps setting.
The background map and MapKit script are outside the offline cache. Companion
downloads no elevation tiles or OpenStreetMap extracts for the forecast.

Opening a ride or reading its [notes](companion.md#ride-and-waypoint-notes) does
not download images. Following a web link or requesting an HTTPS image contacts
the host in the note. That host receives the IP address and the requested path
and query, which may identify a particular route. Companion sends no referrer
and keeps external images out of its offline cache.

## Code reference

In `Companion/src/`, `lib/storage.ts` manages the database,
`state/ride.svelte.ts` restores the session and `sw.js` manages the offline
cache. `lib/map.ts` draws the route and `state/map.svelte.ts` builds the
external links.
