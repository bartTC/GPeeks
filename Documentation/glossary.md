---
summary: >-
  Which words GPeeks uses for its things in the code, the interface and the
  documentation, and what each one means.
---

# Glossary

The words GPeeks uses for its things, in the code, in the interface and in these
documents. One thing has one name: a new word for something that has one already
makes the next reader look for a difference that is not there.

## The route

**Word**

: **What it is**

track

: The line of the route. It comes from the file's `<trk>` elements; a `<rte>`
beside them is left out, and a file with `<rte>` elements alone is read from
those. "Route" is used for the trip as a whole, with its waypoints and plan. In
the code: `GPXTrack`.

segment

: A part of the track that the file keeps apart: a `<trkseg>`, or a `<rte>` of a
file without tracks. Between two segments is a gap. In the code:
`GPXTrack.segments`.

point

: A point of the track as it is in the file, with its distance from the start.
In the code: `TrackPoint`.

distance

: Metres along the track from its start. Every place on the track is named by
it. In the code: `distance`.

stretch

: One of the equally long pieces, about 100 m, the track is cut into. The track
is cut into a whole number of pieces of the same length, so each is 100 m or a
little longer, and longer still on a track above 2000 km; see
[Stretches](distance-and-climbs.md#stretches). The basis of gradient, time,
surface and daylight. In the code: `GradeSegment`, `GPXTrack.stretches`.

run

: Neighbouring points of one gradient band: one line on the map. In the code:
`TrackRun`.

gradient, grade

: Rise over run in per cent; negative downhill. In the code: `grade`.

band

: A range of gradients with one colour. There are two scales of them, for a bike
and on foot. In the code: `GradePalette.Band`.

section

: The part of the track that is chosen or zoomed to. In the code: `zoom`,
`SectionStats`.

climb

: A part of the track that goes up far enough to count: at least 500 m long,
with the minimum ascent and gradient set for its sport; see
[Climbs](distance-and-climbs.md#climbs). In the code: `Climb`.

descent

: The same downhill. In the code a descent is a `Climb` with a negative gain. In
the code: `Climb.isDescent`.

category

: The grade of a climb as in road racing: 4, 3, 2, 1, then HC. It is worked out
from the length times the average gradient, see
[Category](distance-and-climbs.md#category). None for a descent, for a climb
under 3 % and on a route on foot. In the code: `Climb.category`.

elevation, height

: Metres above sea level. In the code: `elevation`.

ascent

: The metres climbed in all, on a track or a part of it. In the code: `ascent`.

elevation profile

: The picture of height over distance, below the map. In the code:
`ElevationPanel`.

surface

: What the road is made of: asphalt, cobbles & paving, compacted, gravel, dirt,
unknown. See [Surface](surface.md). In the code: `SurfaceKind`.

surface match

: The surface kind of one stretch, found in the map data or read from the file;
see [Surface](surface.md). The file keeps the matches as
[saved surface](file-format.md#saved-surface). In the code: `SurfaceSpan`, a
part of the track with one kind.

lookup

: The search of the map data on the Mac for the surface matches of a track; see
[Matching the track to the ways](surface.md#matching-the-track-to-the-ways). In
the code: `SurfaceLoader.load`.

## Waypoints

**Word**

: **What it is**

waypoint

: A place on the route: one of the file's `<wpt>` elements, one the athlete has
hidden (kept in the file as a `gpeeks:hidden` element, see
[A hidden waypoint](file-format.md#a-hidden-waypoint)), or one added in the app.
In the code: `Waypoint`.

kind

: What a waypoint is: food, water, shop, toilet, lodging, shelter, camping,
checkpoint, turnaround, summit, danger, parking, ferry, transport, gas station,
other. In the code: `WaypointKind`.

checkpoint

: Where an event checks, feeds or repairs. The kind that usually has a cut-off.
In the code: `.checkpoint`.

cut-off

: When the athlete has to be through a waypoint at the latest. In the code:
`Waypoint.cutoff`.

finish time

: The cut-off at the finish, a setting of the route. The file and the code call
it `cutoff`; the interface calls it finish time. In the code:
`FileSettings.cutoff`.

stop, planned stop

: The time the athlete plans to stay at a waypoint: a meal, a sleep. "Stop" in
the interface of the Mac. Companion calls it a planned break. In the code:
`Waypoint.stop`.

stopped time per hour, breaks

: Minutes of stopping per hour in motion that nobody plans. A setting of the
route, not of a waypoint. "Stopped time per hour" in the interface of both apps.
Companion calls the time this adds the stop allowance, and says "break" for the
planned stop at a waypoint. In the code: `RideSettings.pauseMinutes`,
`FootSettings.pauseMinutes`.

reserve, buffer, margin

: The time between the estimated arrival and the cut-off, see
[The reserve before a cut-off](times-and-daylight.md#the-reserve-before-a-cut-off).
"Reserve" in the code, "Buffer" in the interface of the Mac. Companion calls it
the margin, see
[Time to a destination](companion-timing.md#time-to-a-destination). In the code:
`cutoffReserve`.

hidden

: A waypoint not drawn on the map or in the profile. It stays in the list and
still counts for the times, but it ends no stage. In the file it is a
`gpeeks:hidden` element rather than a `<wpt>`, unless the settings of the route
include hidden waypoints (see
[A hidden waypoint](file-format.md#a-hidden-waypoint)). In the code:
`Waypoint.hidden`.

off the track

: A waypoint further from the track than the limit set in the settings, see
[Waypoints along the track](distance-and-climbs.md#waypoints-along-the-track).
It has no distance and no times. In the code: `Waypoint.distance == nil`.

note

: What the athlete has written down about a waypoint, kept in the file as the
waypoint's `<desc>`. In the code: `Waypoint.note`.

    Special case for the Karoo export: the first line of `<desc>` holds the
    cut-off and the planned stop, and the note starts on the line below.

source

: The position of the waypoint's `<wpt>` in the file, counted from 0. When the
route is saved, that element is kept and brought up to date, so its text
survives. A waypoint added in the app has none. In the code: `Waypoint.source`.

stage

: A part of the track that ends at a waypoint that ends a stage, or at the
finish; see [Stages](times-and-daylight.md#stages). In the code: `Stage`.

ends a stage

: Whether a stage ends at a waypoint. By default it does for a checkpoint, food,
lodging, camping, a ferry and other transport; the athlete can set it by hand
for any waypoint. A hidden waypoint and one off the track never end a stage. In
the code: `Waypoint.endsStage`.

device

: The GPS device the waypoints of a route are written for, kept in the file. In
the code: `DeviceProfile`.

## The plan

**Word**

: **What it is**

time estimate

: The model that gives a speed for every stretch; see
[Time estimate](time-estimate.md). In the code: `TimeEstimate`.

sport

: What a route is for: cycling, hiking or running. A setting of the route; it
says which model the time estimate uses. In the code: `Sport`,
`FileSettings.sport`.

moving time

: The time in motion, without breaks and stops, for every sport. The interface
names it for each sport (see the next entry). The code and the tools for an
assistant say moving time: `movingTime` and `moving_s`.

riding time, walking time, running time

: The name of moving time in the interface: riding time for cycling, walking
time for hiking, running time for running. In the code:
`TimeEstimate.movingTime`, `Sport.movingTime`, which returns that name.

speed on the flat, pace on the flat

: On foot: the speed on flat, firm ground, the one number the model starts from.
Hiking sets it in km/h, running as a pace (minutes for a kilometre or a mile);
it is kept in km/h. On a bike it is a result: the speed the estimate reaches on
the flat from the other settings, shown in the side panel. In the code:
`FootSettings.pace`.

elapsed

: Time since the start: moving time, breaks and planned stops. In the code:
`elapsed(at:)`.

start

: The planned start of the route, a date and a time. In the code:
`FileSettings.start`.

arrival, departure

: The time of day at a waypoint, before and after its stop. In the code:
`clockTime(at:)`.

maximum ascent per hour

: On foot: the most metres of height gained in an hour, a setting of the route.
A limit, not an average. Uphill no stretch is walked faster than it allows: the
speed is at most the limit divided by the gradient; see
[Hiking and running: gradient and ascent limit](time-estimate.md#hiking-and-running-gradient-and-ascent-limit).
In the code: `FootSettings.climbRate`.

settings of the route

: What the file keeps of the plan: the start, whether day and night are shaded
(`daynight`), the sport and what the estimate assumes for it (rider and bike, or
a speed on foot). See
[The settings of the route](file-format.md#the-settings-of-the-route). In the
code: `FileSettings`.

notes

: What the athlete has written down about the route as a whole: plain text, also
in the route plan, kept in the file (`gpeeks:notes`). No device shows them. Not
a waypoint's note. In the code: `ViewerModel.notes`.

offset

: Two things. Of the rider, walker or runner: km/h added to the speed of the
model. Of a place of supply: metres from the track. In the code:
`RideSettings.offset`, `FootSettings.offset`, `SupplyPlace.offset`.

dusk, dawn, night

: Sun below the horizon; night from 6° below. The exact limits are in
[Dusk and night along the track](times-and-daylight.md#dusk-and-night-along-the-track).
In the code: `DarkSpan`.

route plan

: The route as a text for the phone. In the code: `RoutePlan`.

## Supply

**Word**

: **What it is**

supply

: Where an athlete gets water, food or a bed. In the code: `SupplyLoader`.

place, suggestion

: A place from OpenStreetMap near the track. A suggestion until it is taken over
as a waypoint. In the code: `SupplyPlace`.

reach

: How far from the track a place may be, in metres; see
[Where a place is along the track](supply.md#where-a-place-is-along-the-track).
In the code: `SupplyLoader.reachChoices`.

rank

: How much a place has to offer, from 1 (the least) to 4 (the most), see
[Rank](supply.md#rank). Where flags lie on each other on the map, the one of the
higher rank is on top. In the code: `SupplyPlace.rank`.

gap

: The longest part of the track without a place of the chosen kinds within
reach; see [The longest gap](supply.md#the-longest-gap). In the code:
`supplyGap`.

extract

: The OpenStreetMap data of one region, as Geofabrik offers it. "Map data" in
the interface. In the code: `OSMExtract`.

way

: A line in the OpenStreetMap data: a road or path, or an outline such as that
of a building. It is made of nodes, which are points. The surface is read from
the ways near the track; a place of supply is a node or a way.

## The window

**Word**

: **What it is**

start window

: The window without a file: the recently opened files as cards. In the code:
`Dashboard`.

display panel

: The switches for how the route is drawn on the map and in the profile. An
assistant sets them with `set_display`. In the code: `ContentView.displayPanel`,
`DisplaySetting`, `ViewerModel.fill`.

side panel

: The panel for the settings and notes of the route, its climbs and descents,
and its waypoints. In the code: `SidePanel`.

flag

: A numbered label of a climb, or the label of a suggestion, on the map.

marker

: A waypoint as it is drawn on the map.

tile

: A square of a map at one zoom level, requested by its numbers and not by
coordinates. A map tile is a picture of the maps "OpenStreetMap" and "CyclOSM",
kept in a cache on disk; see
[What is kept, and where](data-on-disk.md#what-is-kept-and-where). A terrain
tile holds heights and is about 6 km wide at 50° N; see
[Where from](elevation-data.md#where-from). In the code: `TileSource`,
`TileCache`, `ElevationLoader.Tile`.

## Assistants

**Word**

: **What it is**

assistant

: A program such as Claude Desktop that reads and changes the open routes for
the user, through the tools GPeeks gives it. "AI agent" in the interface. In the
code: `MCPTools`, `AgentAccess`.

tool

: One thing an assistant can ask of GPeeks or have it do, such as
`get_waypoints`. See [The tools](mcp-server.md#the-tools). In the code:
`MCPTools.definitions`.

prompt

: A text GPeeks gives an assistant for its user to pick instead of typing it,
such as `route_report`. It says which tools to read and what to make of their
answers. See [The prompts](mcp-server.md#the-prompts). In the code:
`MCPPrompts.definitions`.

picture

: The map or the elevation profile of a route as a file, the map a JPEG and the
profile a PNG, which an assistant asks for with `take_picture` and the athlete
saves with File › Save Picture. Drawn at a size of its own, 2400 by 1600 pixels
for the map and 2000 by 600 for the profile, not taken of the window. See
[A picture](mcp-server.md#a-picture). In the code: `RoutePicture`.

id of a route, id of a waypoint

: What an assistant names a route or a waypoint by. A route's id is the first
eight hex digits of the SHA-256 hash of the file's path, a fixed-length
fingerprint of that path. A waypoint's id is a mark, three random characters
chosen anew each time the file is read, then a dash and the waypoint's number,
numbered anew with each reading. An id with a mark from an earlier reading names
no waypoint. See [Routes and their ids](mcp-server.md#routes-and-their-ids) and
[The id of a waypoint](mcp-server.md#the-id-of-a-waypoint). In the code:
`MCPTools.routeID`, `MCPTools.waypointID`.

## Companion

**Word**

: **What it is**

ride

: A route as Companion holds it on the phone: the imported GPX file, the changes
made there and the progress so far. Companion keeps one ride; see
[Data on the device](companion-data.md#data-on-the-device). For hiking and
running the interface says hike and run. In the code:
`Companion/src/state/ride.svelte.ts`.

leg

: The part of the track between two consecutive visible waypoints, with the
start and the finish as the outer ends; see
[Waypoints and legs](companion.md#waypoints-and-legs). A hidden waypoint and one
off the track end no leg. The Mac has stages instead, which end only at some
waypoints. In the code: `legs` in `Companion/src/lib/track.ts`.

timeline

: The ride from the start to the finish as Companion lists it: the start, the
visible waypoints on the track and the finish, each with its forecast arrival
time, the rider between two of them and the daylight along the route; see
[Rendering and performance](companion-performance.md). In the code:
`Companion/src/components/Timeline.svelte`.

moving average

: The speed assumed for the whole ride while moving, without breaks. It comes
from the time estimate of the route or, after a manual correction, from the
rider; see [Speed and moving time](companion-speed.md). For running it is a
pace. In the code: `SpeedChange` in `Companion/src/lib/forecast.ts`, the average
the rider set.
