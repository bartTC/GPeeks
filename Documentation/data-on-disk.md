# Data on the Mac and on the network

What GPeeks keeps on the Mac, where, how large it gets and how to be rid of it;
and what leaves the Mac. The services themselves and their terms are in
[External services](external-services.md).

The GPX file holds the plan, including any [saved surface matches](surface.md).
Downloaded maps and local copies of surface and supply results are caches.
Clearing those caches leaves the matches in the GPX intact. Regional map data is
not updated automatically: once it is deleted there, newer data is downloaded
the next time it is needed.

## What leaves the Mac

GPeeks requires no account. The GPX file stays on the Mac. Update checks request
static files from gpeeks.app.

Opening a route loads the map automatically, including when GPeeks starts with a
route. The start window without an open route draws previews locally. Apple Maps
is the default. GPeeks remembers the selected map style. The map provider
receives the IP address and requests for the visible area. As the view moves
along the route, those requests may reveal where the route runs. See the
[privacy policy](https://gpeeks.app/go/privacy).

| For                                                       | What is sent                                                                  | To                                                            |
| --------------------------------------------------------- | ----------------------------------------------------------------------------- | ------------------------------------------------------------- |
| The maps "OpenStreetMap" and "CyclOSM"                    | IP address and the numbers of the map tiles in view                           | the tile servers of OpenStreetMap and of OpenStreetMap France |
| The maps "Apple Maps", "Satellite" and "Hybrid"           | IP address and MapKit requests for the visible area                           | Apple                                                         |
| Surface and supply                                        | which regions the track runs through, by downloading their extracts           | Geofabrik                                                     |
| Heights                                                   | the numbers of the terrain tiles the track runs through, each about 6 km wide | Amazon S3                                                     |
| The time zone                                             | the first point of the track, once for each area of half a degree             | Apple's geocoder                                              |
| "Get the skill"                                           | a request for the skill page, without route data                              | gpeeks.app, in the browser                                    |
| [Software updates](external-services.md#software-updates) | A request for version data and, for an available update, the release notes    | gpeeks.app                                                    |
| Website, documentation and Mac downloads                  | A request for the selected page without route data                            | gpeeks.app, in the browser                                    |
| "Open in Google Maps"                                     | the place and name of that one waypoint, when the user chooses it             | Google, in the browser                                        |

Nothing is fetched for the surface, the supply and the heights until the user
asks for it. Without saved surface matches, GPeeks automatically checks the
local cache and map data already on the Mac.

With "Enable MCP server" (Settings › AI Integration, off by default), an
assistant on this Mac that the user has set up for it, such as Claude Desktop,
can ask GPeeks for the routes that are open: their names, the paths of their
files and what GPeeks works out for them. GPeeks sends none of it anywhere
itself. What the assistant does with what it reads is up to that assistant: one
that runs at a provider sends it there. See
[GPeeks and an AI assistant: the MCP server](mcp-server.md).

## What is kept, and where

### Caches: `~/Library/Caches/GPeeks`

Everything here can be deleted at any time. It is fetched or worked out again
when needed.

| Folder                                          | What                                                                                       | Size                                                                                                              | Removed                                                                                         |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `tiles/osm`, `tiles/cyclosm`                    | Map tiles, as `z/x/y.png`                                                                  | Up to the limit in Settings > Storage: 1 GB unless changed (250 MB to 5 GB)                                       | By itself, see below; "Clear Cache" in the settings                                             |
| `osm/*.osm.pbf`                                 | The OpenStreetMap extract of each region a track ran through                               | As large as the region, from some ten megabytes to more than a gigabyte. GPeeks says how much before it downloads | Only by "Delete" in the settings                                                                |
| `osm/*.osm.pbf.part`, `osm/*.osm.pbf.part.json` | What has arrived of a download that broke off, and the dated file and its `ETag` it was of | Up to the size of the region                                                                                      | Taken up by the next download of the region, which goes on from there; "Delete" in the settings |
| `osm/index-v1.json`                             | Geofabrik's list of regions                                                                | Small                                                                                                             | Fetched anew after 30 days                                                                      |
| `surface/*.json`                                | The surface found for a track, one file for each track                                     | Small                                                                                                             | With the map data, by "Delete"                                                                  |
| `supply/*.json`                                 | The places found along a track                                                             | Small                                                                                                             | With the map data, by "Delete"                                                                  |

**Map tiles.** A tile is used from disk for 30 days and then fetched anew; if
that fails, the old one is shown. When the folder is over its limit, the tiles
not used for the longest time are deleted until it is down to 80 % of the limit.
This is checked when the app starts, after every 200 tiles written, and when the
settings window opens or the limit changes. Apple's maps are not in this folder:
the system keeps them.

**Map data.** An extract is downloaded once and never brought up to date by
itself. To get newer data, delete the map data in the settings; it is downloaded
again when the surface or the supply is next wanted. The settings show how much
room it takes and for how many regions.

**Surface and supply** cache names include the number of points, track length
and first and last points. Surface cache names also include the
[track checksum](file-format.md#saved-surface). This distinguishes a loop from
the same loop in reverse. Older surface cache files without the checksum are
ignored. Downloaded regional maps remain usable.

### Settings: UserDefaults, `app.gpeeks.GPeeks`

`defaults read app.gpeeks.GPeeks` shows them;
`defaults delete app.gpeeks.GPeeks` puts everything back to how a new
installation has it.

- The settings of the app: units, kind of map, what is shown and coloured, what
  counts as a climb, the limits.
- **Software updates**. The automatic check setting, the time of the last
  attempt and the version skipped, if any. The comparison uses the installed
  version, macOS version and any GPX requirements locally.

- **The files opened lately**, as paths, up to 100. A file that is gone is not
  offered but stays in the list, since a drive may only not be connected. The
  whole list or a single file can be removed.
- **The sport, and rider and bike or the speed on foot, as last set** in any
  file: what a file without settings of its own starts from. Each sport has its
  own.
- **The device, and whether hidden waypoints go to it, as last chosen** in any
  file: what a file that names no device starts from.
- **The time zones found**, by the half degree of latitude and longitude.

The keys are in the code as `static let …Key` on the type each setting belongs
to.

### The GPX file

Waypoints, route settings, notes and compatibility requirements are saved into
the GPX file itself: by Save, or two seconds after each change where the setting
says so. [The GPeeks file format](file-format.md) says what GPeeks writes and
what it leaves alone. Nothing is written next to it.

### The socket for assistants: `~/Library/Application Support/GPeeks`

While "Enable MCP server" is on and GPeeks runs, `app.gpeeks.GPeeks.sock` is
there: the socket by which `GPeeks --mcp`, the process an assistant starts,
reaches the running app. Only the user's own programs can open it. It holds no
data, and it is taken away when the setting is turned off.

"Add to Claude Desktop…" writes the extension, `GPeeks.mcpb`, into the folder
for temporary files, which the system clears by itself.

A picture an assistant asks for (`take_picture`) is written there too, into the
folder `GPeeks Pictures`: a JPEG of the map or a PNG of the elevation profile.
The same picture asked for again takes the place of the one before. The same
picture goes to the assistant with the answer, and with it where that assistant
sends what it reads.

File › Save Picture writes the same kind of picture where the user chooses,
beside the GPX file unless they choose another place.

Nothing else is written. There is no library of routes and no database.

## The test app

`GPeeksTest.app` is another app to the system, `app.gpeeks.GPeeks.test`. Its
settings are deleted at every start, so they are those of a new installation. It
shares the caches folder with GPeeks. While it runs, its socket is in
`$TMPDIR/gpeeks-uitest`; its socket for assistants is
`app.gpeeks.GPeeks.test.sock`, beside that of GPeeks.

The tests (`just mac test`) write to none of this. They use no network and pin
the settings they depend on for the length of the run.
