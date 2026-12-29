---
summary: >-
  Which servers GPeeks talks to, what it sends to each, and under which terms
  the service and its data may be used.
verified: 2026-12-09
---

# External services

Every server GPeeks talks to, what it sends there, and under which terms the
service and its data may be used, according to the pages linked below.

GPeeks requires no account or API key. The Mac requests static update files from
gpeeks.app and uses the services below for route data.

For what leaves the Mac and how to clear downloaded data, see
[Data on the Mac and on the network](data-on-disk.md).

## Services at a glance

| Service                           | Used for                                                                 | Address                                                                         | Cost and access                                    | Licence of the data                                                     |
| --------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------- | -------------------------------------------------- | ----------------------------------------------------------------------- |
| OpenStreetMap standard tiles      | The map "OpenStreetMap"                                                  | `https://tile.openstreetmap.org/{z}/{x}/{y}.png`                                | Free, no key, best effort, bound to a usage policy | ODbL 1.0, © OpenStreetMap contributors                                  |
| CyclOSM tiles                     | The map "CyclOSM"                                                        | `https://{a,b,c}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png`         | Free, no key, fair use                             | Data ODbL 1.0; map style BSD-3-Clause                                   |
| Geofabrik download server         | OpenStreetMap extracts for surface and supply                            | `https://download.geofabrik.de/index-v1.json` and the `.osm.pbf` files it lists | Free, no key                                       | ODbL 1.0                                                                |
| Terrain Tiles (Mapzen, on AWS)    | Heights for a track                                                      | `https://s3.amazonaws.com/elevation-tiles-prod/terrarium/12/{x}/{y}.png`        | Free, no key, public S3 bucket                     | Mixed: public domain and open government licences, attribution required |
| Apple MapKit                      | The maps "Apple Maps", "Satellite" and "Hybrid", and the map view itself | Apple's servers, through the system                                             | Free with macOS, no key                            | Proprietary, Apple's terms                                              |
| Apple geocoder (`CLGeocoder`)     | Time zone at the start of a track                                        | Apple's servers, through the system                                             | Free with macOS, no key, rate limited              | Proprietary, Apple's terms                                              |
| Google Maps                       | "Open in Google Maps" for a waypoint or a place of supply                | `https://www.google.com/maps/search/…`                                          | A link opened in the browser                       | Not used as data                                                        |
| [GPeeks skill](../Contrib/Skills) | "Get the skill" in Settings › AI Integration                             | `https://gpeeks.app/go/skill`                                                   | A link opened in the browser                       | Not used as data                                                        |
| GPeeks updates                    | Version check and release notes                                          | `https://gpeeks.app/go/updates` and `https://gpeeks.app/go/changelog`           | HTTPS, no account                                  | GPeeks release information                                              |
| GPeeks website                    | Home page and documentation                                              | `https://gpeeks.app/` and `https://gpeeks.app/go/docs`                          | A link opened in the browser                       | Not used as data                                                        |
| GPeeks downloads                  | Mac download page                                                        | [Mac downloads](https://gpeeks.app/go/download)                                 | A link opened in the browser                       | Not used as data                                                        |
| GNU licence text                  | The licence in About GPeeks                                              | `https://www.gnu.org/licenses/gpl-3.0.html`                                     | A link opened in the browser                       | Not used as data                                                        |
| Legal notice                      | The legal notice in About GPeeks                                         | `https://gpeeks.app/legal-notice/`                                              | A link opened in the browser                       | Not used as data                                                        |

## Website links

The browser opens the home page, documentation, skill instructions or Mac
download page only on request. The links carry no route data. The addresses
under `/go/` redirect to the current pages so that links in older releases keep
working when a page moves. GitHub hosts the Mac disk image. The browser
downloads it from there; GPeeks sends nothing to GitHub.

## Software updates

A notification means that a newer published Mac release is available and that
its minimum macOS version is not newer than the installed one. A manual check
reports a newer release that needs a newer macOS instead. GPeeks never downloads
or installs a disk image. The download page opens in the browser on request.

Automatic checks are enabled by default. GPeeks checks at startup if at least 24
hours have passed since the last attempt. A check at 08:00 on Monday allows
another automatic check from 08:00 on Tuesday. Choosing Skip This Version
suppresses automatic reminders for that release. Choosing Remind Me Later clears
a previous skip and starts a new 24-hour interval. A manual check always runs,
including for a skipped release and with automatic checks off. Every check
counts as the last attempt, including a manual check and a check for a file.

The first request fetches version information as JSON. The latest published Mac
release with a disk image supplies the version, publication date, minimum macOS
version and supported GPX reader and writer levels. Drafts and prereleases are
excluded. Version numbers compare one component at a time, so 1.10 is newer than
1.9 and 1.9 equals 1.9.0. Only an offered update triggers a second request for
the release notes of the last five releases. If those are unavailable, the
update can still be downloaded in the browser. A failed version check gives no
automatic notification. A manual check reports the failure. A version in another
form than 1.2 or 1.2.3 cannot be compared: an automatic check then stays silent,
and a manual check reports the failure.

Both requests use HTTPS and identify the app as `GPeeks`. Cloudflare receives
the IP address, request time and requested path as for other requests to
[the website](https://gpeeks.app/go/privacy). The requests include no installed
version, device identifier, GPX filename, coordinates or file requirements. The
comparison takes place on the Mac.

[GPX compatibility](file-format.md#file-compatibility) works offline. A check
requested from the alert of an incompatible file also compares its minimum
levels with the published release. For example, a plan requiring reader 2 and
writer 3 can open read-only with a release supporting 2 and 2. An app at reader
level 1 cannot open it and is offered that release, with the note that the file
will open read-only. If the file already opens read-only, only a release that
can also save it qualifies; without one, GPeeks reports that the latest release
cannot save changes to this file. A check never changes the open plan or its
write protection.

## OpenStreetMap standard tiles

- **Sent:** the numbers of the tiles in view and the User-Agent
  `GPeeks/<version> (+https://gpeeks.app)`, with the version of the app. A tile
  is a square image of the map at one zoom level, named by its zoom, x and y
  numbers. The User-Agent is the name the app gives itself in its requests to
  the map servers.
- **Terms:** the
  [tile usage policy](https://operations.osmfoundation.org/policies/tiles/) of
  the OpenStreetMap Foundation. The data is free; the tile servers are not a
  free resource: they run on donations, with no guarantee, and an app can be
  blocked without notice. The policy asks for:
  - a visible credit on the map. GPeeks shows "© OpenStreetMap contributors" at
    the top right of the map, and in the corner of a picture of the map that an
    assistant asks for, which leaves the window.
  - a User-Agent that names the app. GPeeks sends one, with the address of its
    website as the contact, which the policy calls optional.
  - a local cache that honours the server's caching headers, or keeps tiles at
    least 7 days where it cannot read them. GPeeks keeps every tile for 30 days
    and does not read the headers. An older tile is requested again; if that
    fails, it is shown. The cache is also pruned when it is over its size limit,
    the least recently used tiles first.
  - no bulk download, no prefetching, no offline maps.
  - no heavy use: an app whose use degrades the service may be blocked.
- **Licence of what is shown:**
  [ODbL 1.0](https://www.openstreetmap.org/copyright) for the data. Not public
  domain: credit is required.

## CyclOSM tiles

- **Sent:** as in the OpenStreetMap section.
- **Terms:** [cyclosm.org](https://www.cyclosm.org/) offers the tiles "under a
  fairuse tile policy"; the project's
  [README](https://github.com/cyclosm/cyclosm-cartocss-style) says they can be
  reused under the general OpenStreetMap tile usage policy, so the points listed
  under OpenStreetMap standard tiles apply. The servers are run by OpenStreetMap
  France, a volunteer association. There is no published limit and no guarantee.
- **Licence:** the data is ODbL 1.0, the map style BSD-3-Clause. GPeeks shows "©
  OpenStreetMap contributors · Map style: CyclOSM".

## Geofabrik download server

- **Sent:** a request for the list of regions (kept for 30 days), when the
  surface or the supply is wanted for a file and no result is kept for it. Then,
  for each region the track runs through that is not on the Mac, a request for
  the size of its extract (`HEAD`) and, once the user chooses Download, for the
  extract itself, with the User-Agent above: up to three at once, and a download
  that broke off asks the dated file for the rest (`Range`, `If-Range`), as
  Geofabrik advises for slow connections. Geofabrik learns which regions, not
  the track.
- **Terms:**
  ["This open data download service is offered free of charge by Geofabrik GmbH"](https://download.geofabrik.de/),
  a company in Karlsruhe. No key, no guarantee. The index file GPeeks reads is
  the one Geofabrik
  [documents for programs](https://download.geofabrik.de/technical.html).
- **Licence:** ODbL 1.0, as all OpenStreetMap data. What GPeeks works out from
  it (surface of a stretch, places of supply) is shown with "© OpenStreetMap" in
  the surface legend, and About GPeeks credits it under "Surface and supply".
  Waypoints taken over from the suggestions hold OpenStreetMap data too, and so
  does what an assistant is answered about the surface and the places: whoever
  passes it on publicly has to credit OpenStreetMap.

## Terrain Tiles

- **Sent:** the numbers of the zoom 12 tiles the track runs through (a tile is
  about 6 km wide at 50° N). The points of the track are not sent. No User-Agent
  of GPeeks' own. The request is made only when the user chooses Load Elevation
  Data or Replace Elevation Data…, for a file whose heights are missing or are
  to be replaced.
- **Terms:** a public dataset in the
  [Registry of Open Data on AWS](https://registry.opendata.aws/terrain-tiles/),
  "managed by Mapzen, a Linux Foundation project". The bucket is public and
  needs no account. Mapzen the company closed in 2018. The tiles have been
  available since, but no availability is promised.
- **Failure:** if any tile cannot be loaded, no heights are taken from the
  tiles. A file that already has heights keeps them, and the app reports the
  error. A file without heights gets none.
- **Licence:** not one licence. The tiles are put together from many sources,
  listed in the dataset's
  [attribution page](https://github.com/tilezen/joerd/blob/master/docs/attribution.md),
  which is what the registry names as the licence:
  - SRTM, GMTED2010, 3DEP (USGS) and ETOPO1 (NOAA): public domain, credit
    requested.
  - EU-DEM for Europe: Copernicus data, free and open, credit required.
  - national models (Austria, Norway, the United Kingdom, Canada, Australia, New
    Zealand, Mexico, ArcticDEM): open licences of each country, credit required.
  - Credit is to "appear in a place that is reasonable to the medium".
- **Credit:** the whole list is in About GPeeks, under "Data Sources", with the
  credits for the maps and the OpenStreetMap data. A file GPeeks writes heights
  into carries no credit.

## Apple MapKit

- **Sent:** IP address and requests for the visible map area when a route opens
  or the view changes with "Apple Maps", "Satellite" or "Hybrid". With the maps
  "OpenStreetMap" and "CyclOSM", GPeeks' own tiles replace Apple's map content.
  A Quick Look preview of a GPX file always uses Apple Maps and sends the same
  requests for the area of the route.
- **Terms:** part of macOS and used under Apple's terms for it, which were not
  read for this list. MapKit shows Apple's own credit and legal link on the map.
  The map data is proprietary (Apple and its suppliers) and may not be copied
  out of the map. A picture of the map that an assistant asks for has Apple's
  map in it with these maps, and "Apple Maps" in its corner, not Apple's own
  credit and legal link. No rule of Apple's was found for such a picture; it is
  made for the user who asked for it, as a screenshot of the window would be.

## Apple geocoder

- **Sent:** the first point of the track, when a file is opened or its track is
  reversed, and only if no answer is kept for the area of half a degree around
  it. The answers are kept in the settings. This is the one place where a point
  of the track leaves the Mac. A Quick Look preview asks in the same way and
  keeps its answers apart from those of the app.
- **Terms:** part of macOS, as MapKit. Apple limits how often an app may ask;
  GPeeks asks once for each area, and again only after a request that failed.

## Google Maps

- **Sent:** nothing by GPeeks. The menu item opens a link in the user's browser
  with the spot's latitude and longitude. For a place of supply, the link also
  searches for its name; from there on it is between the browser and Google.
- **Terms:** such links are the documented
  [Maps URLs](https://developers.google.com/maps/documentation/urls/get-started),
  free and without a key; that page was not read again for this list.

## Open points

- **The tile cache and the caching headers.** The policy for
  `tile.openstreetmap.org` wants the headers honoured; GPeeks uses a fixed 30
  days.
- **Many users.** The two tile servers and Geofabrik are run on donations or as
  a courtesy, for moderate use. None of them asks an app to sign up or to ask
  first; the tile usage policy says access may be blocked, without notice, if
  use degrades the service. That suits GPeeks while few people use it. The ways
  out, should an operator block it:
  [maps from a service that needs a key, with a key of the user's own](https://github.com/bartTC/GPeeks/issues/10)
  and
  [surface and supply data from a server for GPeeks, in tiles along the route](https://github.com/bartTC/GPeeks/issues/7).

## Code reference

Server addresses are in `Sources/GPeeks/Services.swift`: change a moved server
there.

- **OpenStreetMap standard tiles:** `MapKind.tileSource` and `TileRenderer` in
  `MapView.swift`; the cache is `TileCache.swift`.
- **CyclOSM tiles:** as above.
- **Geofabrik download server:** `OSMExtracts` in `OSMData.swift`;
  `SurfaceLoader` and `SupplyLoader` read the files; `MapDataLoader` in
  `MapDataLoader.swift` fetches the extracts.
- **Credits:** `Credits` in `Services.swift`.
- **Terrain Tiles:** `ElevationLoader` in `Elevation.swift`; used by "Load
  Elevation Data" and Edit > Replace Elevation Data….
- **Apple MapKit:** `TrackMapView` in `MapView.swift`.
- **Apple geocoder:** `findTimeZone` in `ViewerModel.swift`.
- **Google Maps:** `GoogleMaps` in `GPX.swift`.
