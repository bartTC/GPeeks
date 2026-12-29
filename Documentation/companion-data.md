---
summary: >-
  What Companion keeps of a ride on the phone, how it works offline, and which
  external services it contacts.
---

# Local storage, offline use and external services

Companion keeps one ride on the device. Opening the ride offline requires two
independent pieces of data, the saved GPX file and a complete local copy of the
application. On each load Companion rebuilds the surface of each stretch from
the [surface saved in the GPX](file-format.md#saved-surface). Apple's background
map, which the full map can show behind the route, is separate.

## Data on the device

| Storage                                 | Contents                                                                                                                                                                                              | Lifetime                                       |
| --------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| IndexedDB, the browser's local database | The original GPX file, its filename, a ride identifier, local edits and the session state                                                                                                             | One ride per site and application path         |
| Browser local storage                   | Display units, Apple Maps preference, [GPS limits](companion-gps.md#location-readings), default alarm duration and [shortcut test confirmation](companion-alarms.md#confirmation-and-platform-limits) | Shared across rides on the same origin         |
| Service worker cache                    | Versioned application files                                                                                                                                                                           | Replaced when a complete update becomes active |
| Session memory                          | Parsed track, calculated times and distance samples used for daylight                                                                                                                                 | Rebuilt when the application restarts          |

The saved session contains the last confirmed speed change, which is the
[manual moving average](companion-speed.md#manual-correction-during-a-ride),
break edits by waypoint, the position along the route, its time, the target and
the state of the current stop. It also records whether Companion has already
asked for a missing moving average. Companion asks once per import, for a
[file without an estimate](companion-speed.md#files-without-an-estimate), and
there is no forecast until the user confirms a value. A zero duration overrides
a stop in the GPX, so that waypoint has no planned break. The GPX contains the
coordinates of the planned route. Companion saves no history of raw GPS
readings.

Companion stores edits to the planned start, cut-offs, waypoint names and types,
and ride and waypoint notes separately from the original GPX file. Each edit
belongs to one import, the opening of one GPX file, so a new import starts with
none. A change takes effect after the local database confirms the write. An
older copy in another tab cannot overwrite a more recent edit.

The first unambiguous [on-track reading](companion-gps.md#off-track-positions)
starts saved progress. Off-track readings before it leave the position at zero
and supply distances only: the distance to the track and the straight-line
distance to the next waypoint. Ordinary progress is written at most once every
15 seconds. Arrival, departure, a change of target, the finish and hiding the
page also trigger a write. The
[forecast refresh](companion-timing.md#time-to-a-destination), also every 15
seconds, runs on a separate timer.

## Replacement, reset and recovery

A new import replaces the saved ride. The replacement clears the edits and
writes the file and session in one database transaction, even when the filename
is unchanged. An invalid file or a failed write leaves the previous ride intact.
Without a previous ride, a storage failure permits a session in memory only,
which ends when the page is reloaded or closed. The original file stays
unchanged in all cases.

The [compatibility check](companion.md#file-compatibility) works offline and
also runs when a saved ride is reopened. If the installed version of Companion
cannot read a saved plan because the file requires a higher reader level, the
ride stays closed. The GPX file, the edits and the ride progress remain in the
database for a later version to reopen.

A reset, which the rider requests in the settings, keeps the file, local edits
and planned breaks, applies the manual average from distance zero and clears
progress. The dates of the planned start and cut-offs stay fixed. Both
replacement and reset assign a new ride identifier. A page still open on the
previous identifier cannot overwrite the new progress.

On restart Companion reads the [GPX](companion.md) again and applies the saved
edits before restoring the last position. The saved time distinguishes that
position from a fresh reading: the restored position counts as stale until a new
reading arrives. The browser or operating system can remove site data, including
the saved ride.

## Offline availability and updates

A service worker caches the application files as a set. Installation checks each
file against the SHA-256 value that the build records for it. An incomplete
download leaves the previous version active. **Route available offline**
requires a ride saved in the database and confirmation from the active service
worker that all required files are in its cache.

The application checks for updates at launch, on return to the foreground and
when connectivity returns. A new version waits for activation or for the last
page using the previous version to close. Activation removes obsolete caches for
that application path. It leaves the ride database in place.

## External services

Reading a GPX file, matching [positions](companion-gps.md), estimating
[moving times](companion-speed.md) and calculating daylight run on the device.
Companion has no server endpoint for uploading a ride or GPS history.

| Service                 | When used                                                                         | Data involved                                                                                                                                                                                                      |
| ----------------------- | --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Companion host          | Initial load and update checks                                                    | Application files and version information                                                                                                                                                                          |
| Browser Geolocation API | Live location while the page is visible                                           | The device supplies coordinates, accuracy and time, and may supply heading and speed.                                                                                                                              |
| Apple MapKit JS         | Full map open online with Apple Maps enabled and a MapKit token set at build time | The page loads Apple's script from `cdn.apple-mapkit.com`. The library running in the browser receives route, waypoint and rider coordinates. Apple receives the IP address and requests for the visible map area. |
| Google Maps             | Following a waypoint link to `www.google.com/maps/search/`                        | Latitude and longitude                                                                                                                                                                                             |
| Apple Maps              | Following a waypoint link to `maps.apple.com` on Apple devices                    | Waypoint name, latitude and longitude                                                                                                                                                                              |
| Apple Shortcuts         | An [alarm request](companion-alarms.md) on iPhone                                 | Shortcut name and local time                                                                                                                                                                                       |

Apple Maps is off by default. Companion always draws the dashboard preview
locally. It also draws the full map locally when Apple Maps is off, the device
is offline or the build has no MapKit token. The drawing preserves gaps between
GPX segments. External waypoint links work independently of the Apple Maps
setting. Apple's background map and the MapKit script are outside the offline
cache. Companion downloads no elevation tiles or OpenStreetMap extracts for the
forecast.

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
