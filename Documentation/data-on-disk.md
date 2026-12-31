---
summary: >-
  What GPeeks keeps on the Mac, where, and how to delete it, and what leaves the
  Mac.
---

# Data on the Mac and on the network

What GPeeks keeps on the Mac, where, how large it gets and how to be rid of it;
and what leaves the Mac. The services themselves and their terms are in
[External services](external-services.md).

The GPX file holds the plan, including any [saved surface matches](surface.md):
the surface type along the track, which the time estimate uses. Map tiles, map
data, and the surface and supply results worked out from it are caches. The
settings delete them (Settings › Storage): the tiles by "Clear Cache", the rest
by "Delete". Deleting caches leaves the matches in the GPX intact. Map data is
not updated automatically: once it is deleted, newer data is downloaded the next
time it is needed.

## What leaves the Mac

GPeeks requires no account. The GPX file stays on the Mac. Update checks request
static files from gpeeks.app.

Opening a route loads the map automatically, including when GPeeks starts with a
route. The start window without an open route draws previews locally. Apple Maps
is the default. GPeeks remembers the selected map. The map provider receives the
IP address and requests for the visible area. As the view moves along the route,
those requests may reveal where the route runs. See the
[privacy policy](https://gpeeks.app/go/privacy).

A Quick Look preview of a GPX file, which the Finder shows at the space bar,
loads Apple Maps for the area of the route in the same way, whether or not
GPeeks is running.

| For                                                                       | What is sent                                                                                     | To                                                            |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- |
| The maps "OpenStreetMap" and "CyclOSM"                                    | IP address and the numbers of the map tiles in view                                              | the tile servers of OpenStreetMap and of OpenStreetMap France |
| The maps "Apple Maps", "Satellite" and "Hybrid", and a Quick Look preview | IP address and MapKit requests for the visible area                                              | Apple                                                         |
| Surface and supply                                                        | which regions cover the track and its supply search, by downloading their extracts               | Geofabrik                                                     |
| Heights                                                                   | the numbers of the terrain tiles the track runs through, each about 6 km wide                    | Amazon S3                                                     |
| The time zone, in the app and in a Quick Look preview                     | the first point of the track, once for each area of half a degree                                | Apple's geocoder                                              |
| "Get the skill"                                                           | a request for the skill page, without route data                                                 | gpeeks.app, in the browser                                    |
| [Software updates](external-services.md#software-updates)                 | A request for version data and, for an available update, the release notes                       | gpeeks.app                                                    |
| Website, documentation and Mac downloads                                  | A request for the selected page without route data                                               | gpeeks.app, in the browser                                    |
| "Open in Google Maps"                                                     | the place of that one waypoint, and for a place of supply its name too, when the user chooses it | Google, in the browser                                        |

Nothing is fetched for the surface, the supply and the heights until the user
asks for it. Looking up which extracts a track needs downloads none of them:
GPeeks fetches Geofabrik's list of regions when the copy on the Mac is missing
or older than 30 days, and asks Geofabrik for the size of each extract that is
missing. An extract itself is downloaded only after the user agrees. Without
saved surface matches, GPeeks checks the local cache and the map data already on
the Mac by itself, and downloads nothing for this. After the user removes the
surface matches from a route, that check stays off for the route until it is
opened again.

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

**Map tiles.** A tile, a square of the map at one zoom level, is used from disk
without a request for 30 days after it was fetched, and fetched anew after that;
if that fails, the old one is shown. When the folder is over its limit, the
tiles not used for the longest time are deleted until it is down to 80 % of the
limit. This is checked when the app starts, after every 200 tiles written, and
when the settings window opens or the limit changes. Apple's maps are not in
this folder: the system keeps them.

**Map data.** The extract of a region, the OpenStreetMap data Geofabrik offers
for it, is downloaded once and never brought up to date by itself. To get newer
data, delete the map data in the settings; it is downloaded again when the
surface or the supply is next wanted. The settings show how much room it takes
and for how many regions.

**Surface and supply** cache names include the number of points, track length
and first and last points. Surface cache names also include the
[track checksum](file-format.md#saved-surface). This distinguishes a loop from
the same loop in reverse. Surface cache files written before version 1.1 have no
checksum in their names. GPeeks does not read them; it works the surface out
again from the map data. Map data missing on the Mac is downloaded only when the
user agrees to it. Map data already downloaded stays usable. GPeeks rebuilds
supply results from the local extracts if the cached search predates separate
categories for huts, campsites, caravan sites and shelters. Supply results
include the distance searched. A cache without this distance covers 1 km.

### Settings: UserDefaults, `app.gpeeks.GPeeks`

`defaults read app.gpeeks.GPeeks` shows them;
`defaults delete app.gpeeks.GPeeks` puts everything back to how a new
installation has it.

- The settings of the app: units, the selected map, what is shown and coloured,
  what counts as a climb, and the limits: how far off the track a waypoint may
  be and the largest size of the tile cache.
- **Supply**. Pinned categories, selected categories and the distance from the
  track apply to all routes. A saved selection that included Lodging continues
  to include huts after the upgrade.
- **Software updates**. The automatic check setting, the time of the last
  attempt and the version skipped, if any. The comparison uses the installed
  version, macOS version and any GPX requirements locally.

- **The files opened lately**, as paths, up to 100. A file that is gone is not
  offered but stays in the list, since a drive may only not be connected. The
  whole list or a single file can be removed.
- **The sport and its numbers, as last set** in any file: what a file without
  settings of its own starts from. The numbers are those of the rider and bike,
  or the speed on foot. Each sport has its own.
- **The device, and whether hidden waypoints go to it, as last chosen** in any
  file: what a file that names no device starts from.
- **The time zones found**, by the half degree of latitude and longitude.

Each key is the value of a `…Key` constant on the type the setting belongs to.
Examples: `tileCacheLimitMB` for the tile cache size, `autosave` for saving
every change at once, `agentAccess` for the MCP server.

The app that opens GPX files, chosen in Settings › General, is no setting of
GPeeks. macOS keeps it with the default apps of every other file type, and the
Finder's Get Info window changes the same choice.

### The GPX file

Waypoints, route settings, notes, saved surface matches and compatibility
requirements are saved into the GPX file itself: by Save, or two seconds after
each change where "Save all changes to the GPX file immediately" is on.
[The GPeeks file format](file-format.md) says what stands in the file, and
[Opening and saving a GPX file on the Mac](reading-and-writing-gpx.md#what-a-save-changes)
what a save changes and what it leaves alone. Nothing is written next to it.

### The Quick Look preview: `~/Library/Containers/app.gpeeks.GPeeks.QuickLook`

macOS makes this folder for the sandbox the preview runs in. A preview reads
none of what GPeeks keeps and keeps its own there: the time zones found, the
sport and its numbers of the files previewed, and what MapKit caches. The folder
can be deleted at any time; macOS makes it again for the next preview.

### The socket for assistants: `~/Library/Application Support/GPeeks`

While "Enable MCP server" is on and GPeeks runs, `app.gpeeks.GPeeks.sock` is
there: the socket by which `GPeeks --mcp`, the process an assistant starts,
reaches the running app. Only the user's own programs can open it. It holds no
data, and it is taken away when the setting is turned off.

"Add to Claude Desktop…" writes the extension, `GPeeks.mcpb`, into the folder
for temporary files, which the system clears by itself.

A picture an assistant asks for (`take_picture`) is written into the folder
`GPeeks Pictures` among the temporary files, which the system clears by itself:
a JPEG of the map or a PNG of the elevation profile. The same picture asked for
again takes the place of the one before. The same picture goes to the assistant
with the answer, and with it where that assistant sends what it reads.

File › Save Picture writes the same kind of picture where the user chooses,
beside the GPX file unless they choose another place.

Nothing else is written. There is no library of routes and no database.

## The test app

`GPeeksTest.app` is a build of GPeeks for automated checks and the screenshots,
with the bundle ID `app.gpeeks.GPeeks.test`. Its settings are its own and are
deleted at every start, its socket for assistants is
`app.gpeeks.GPeeks.test.sock` beside that of GPeeks, and it shares the caches
folder with GPeeks.
[Working on GPeeks](https://github.com/bartTC/GPeeks/blob/main/CONTRIBUTING.md#trying-it-in-the-app)
describes how it is driven.
