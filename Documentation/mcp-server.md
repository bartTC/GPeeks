---
summary: >-
  How an assistant such as Claude reads and changes the routes open in GPeeks:
  connecting it, its tools and prompts, and what a change does.
---

# GPeeks and an AI assistant: the MCP server

An assistant such as Claude can work on the routes open in GPeeks: say where the
night begins or which shop is open on arrival, or put the checkpoints of an
event in as waypoints, while the map follows. For that GPeeks is a server of the
[Model Context Protocol](https://modelcontextprotocol.io) (MCP). It is off until
the user turns it on.

GPeeks has to be open while the assistant works on a route. What the assistant
changes takes effect at once, and each change is one step of Undo. The assistant
never saves: GPeeks saves by itself where its setting says so, and otherwise the
user does.

GPeeks sends nothing of the route anywhere for this. What the assistant reads
goes where that assistant sends it. A map that `show`, `take_picture` or
`set_display` brings up is loaded from its provider as the window loads it: see
[Data on the Mac and on the network](data-on-disk.md#what-leaves-the-mac).

The first sections are for using it. From [How it works](#how-it-works) on, the
document describes the tools and the protocol for whoever works on them.

## Connecting an assistant

The setting **Enable MCP server** turns the server on. An assistant is connected
in one of two ways.

- **As an extension of Claude Desktop.** GPeeks makes the extension and hands it
  to Claude Desktop, which asks whether to install it. The extension holds no
  copy of GPeeks: it starts the app where it lies on the Mac. After GPeeks is
  moved to another folder, the extension has to be added again.

- **As a command**, for Claude Desktop or any other assistant that starts an MCP
  server this way. The entry names the app where it lies on the Mac. In Claude
  Desktop it goes into the `mcpServers` of
  `~/Library/Application Support/Claude/claude_desktop_config.json` (Settings ›
  Developer › Edit Config there), which Claude Desktop reads when it starts:

  ```json
  {
    "mcpServers": {
      "gpeeks": {
        "command": "/Applications/GPeeks.app/Contents/MacOS/GPeeks",
        "args": ["--mcp"]
      }
    }
  }
  ```

If a tool answers "GPeeks does not answer", GPeeks is not open, the server is
off, or GPeeks did not answer within 30 seconds. None of these needs the
assistant to be started again.

The skill in `Contrib/Skills/gpeeks` tells an assistant how a route is kept in
its GPX file, for changing it while GPeeks is closed.

## What to ask for

The tools give an assistant what the window shows and let it change what a click
changes:

- "Where am I when it gets dark, and how much of the second climb is in the
  night?"
- "Find water about every 50 km and add the places as waypoints."
- "Put a sleep of four hours at the hotel in Röbel. Do I still make the cut-off
  at CP3?"
- "What power do I need to finish before the finish closes?"
- "Which larger towns does the route pass? Add them as waypoints."
- "Show me the part between the two ferries."
- "Take a picture of the hardest climb, of the map and of its profile."
- "Show me the third climb on the CyclOSM map, with the surface."

The assistant sees which routes are open and which window is in front, so "this
route" is the one in the front window.

## A report on a route

Besides the tools GPeeks gives the assistant a prompt, **Route report**
(`route_report`): a text to pick in the assistant instead of typing it, where
the assistant lists what its servers offer, such as a menu at the message field
or a slash command. With it the assistant reads the route in front and writes a
report to keep and take along: the figures of the route, what matters on it, the
stages, the way with every waypoint, the climbs, the night, the surface, and
where water and food are far apart.

What the user writes beside the prompt comes first: which route, which parts,
how long, and where the report is to go, such as a notes app. Without that it is
Markdown, in the language and the units of GPeeks.

The report is the assistant's text: it reads the figures from GPeeks and writes
them down, and what it says matters is its own reading. The way as GPeeks itself
writes it, the same each time, is the route plan in the File menu.

## How it works

Two processes, and the route is in one of them only.

- **`GPeeks --mcp`** is started by the assistant and speaks MCP on standard
  input and output, one JSON-RPC message on each line. It opens no window and
  holds no route. The handshake, the list of tools and the prompts it answers
  itself, so the assistant can start it while GPeeks is not running.
- **The running app** carries out every call of a tool. While the setting is on
  it listens on a socket in the file system,
  `~/Library/Application Support/GPeeks/app.gpeeks.GPeeks.sock`, which only the
  user's own programs can open. `GPeeks --mcp` sends it one line for each call,
  `{"tool": …, "arguments": …}`, and gets one line back, `{"text": …}` or
  `{"error": …}`; a picture goes along as `{"image": …}`, its file in base64,
  with its kind as `{"imageType": …}`. It waits 30 seconds for the answer.
  Without one in that time, the assistant is told that GPeeks does not answer;
  the app still carries out the call.

In the app a tool is one more caller of `ViewerModel`, as a view is: it reads
what a view reads and calls what a click calls. Nothing is worked out for an
assistant that the window does not work out too, with one exception,
`estimate_with`, which runs the estimate with settings the route does not have.

## Routes and their ids

`list_routes` gives the routes open in the windows. Every other tool takes one
of them as `route`, by its id: the first eight hex digits of the SHA-256 of the
file's path, such as `78e44345`.

- The id stays the same for as long as the file stays where it is, over a
  restart of GPeeks too. A file that is moved or renamed has another.
- An id of no open route is refused, with the list of those that are open.
- There is no "window in front" as a default: between two calls the user may
  have clicked another window. `list_routes` says which is in front.

## What every tool keeps to

- **Units.** Distances are kilometres along the track (`km`, `from_km`,
  `to_km`), heights and distances from the track metres (`_m`), durations
  seconds (`_s`), whatever units the app shows. Times of day carry the UTC
  offset of the route's time zone. A key whose value is not known is left out:
  without a start there is no time of day anywhere.
- **A part of the route** is `from_km` to `to_km`. One that ends beyond the
  finish ends there; one that begins beyond it, or ends before it begins, is
  refused.
- **No list is longer than 200 rows.** One that would be says so: the track
  takes a wider step and names it, the places of supply say how many were left
  out, the surface gives its shares only.
- **What is missing is said.** Where the surface or the places are not known, or
  a route has no start, the answer has a hint that says what the user can do in
  GPeeks. No tool starts a download of map data: where regional maps are
  missing, the user agrees to the download in GPeeks' window.
- **An argument a tool does not know is refused**, with the list of those it
  takes.
- **A call that cannot be carried out in full changes nothing.** Its answer is
  an error with a sentence that says what is wrong.
- The answer of a tool is JSON as text, with one row of a list on each line.

## The tools

### Reading

| Tool             | Takes                                                                                                                                                                                                                                 | Answers                                                                                                                                                                                                                                                                                                                                                                     |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `list_routes`    | nothing                                                                                                                                                                                                                               | every open route: id, name, file, length, whether it has changes not saved, whether its window is in front                                                                                                                                                                                                                                                                  |
| `get_overview`   | `route`                                                                                                                                                                                                                               | length, ascent and descent; the time estimate with breaks, planned stops and the finish; the settings the estimate runs on; the time zone; `notes`, what the user has written down about the route as a whole; how many waypoints, stages, climbs and descents; what is still loading; `view`, the part zoomed to; `display`, the selected map and the switches             |
| `get_section`    | `route`, `from_km`, `to_km`                                                                                                                                                                                                           | the same numbers for any part: length, ascent, descent, lowest and highest point, moving time, breaks and stops, when the athlete enters and leaves it, how much of it is at night, the surface in per cent                                                                                                                                                                 |
| `get_track`      | `route`; `from_km`, `to_km`, `step_km` (1 unless given, 0.1 at least)                                                                                                                                                                 | `step_km`, the step taken; `finest_step_km` and `finest_part_km`, the smallest step and the longest part that can be read with it; `points`, a row at every step: `km`, `lat` and `lon`, `ele_m`, and `moving_s` since the start                                                                                                                                            |
| `get_waypoints`  | `route`; `from_km`, `to_km`, [`kinds`](file-format.md#the-kinds), `include_hidden` (true unless given)                                                                                                                                | every waypoint with its `id`, name, kind, place and kilometre, arrival, stop and departure, cut-off and [reserve](times-and-daylight.md#the-reserve-before-a-cut-off) (`ok`, `tight`, `late`), whether a stage ends there, and its note; one [off the track](distance-and-climbs.md#waypoints-along-the-track) has `off_track` and is listed only when no part is asked for |
| `get_stages`     | `route`                                                                                                                                                                                                                               | the table of stages: where each ends, kilometres, ascent and descent, moving time, moving time at night, time at its end                                                                                                                                                                                                                                                    |
| `get_climbs`     | `route`; `from_km`, `to_km`, `descents`, `min_category` (only that category and harder; 0, HC, is the hardest, and a climb without a category is then left out)                                                                       | the climbs, or the descents: number, from and to, gain, average and steepest gradient, category, moving time, times of day at the foot and the top, `same_as` (the number of the first climb up the same road)                                                                                                                                                              |
| `get_daylight`   | `route`; `from_km`, `to_km`                                                                                                                                                                                                           | `dark`, the parts covered at twilight or at night, and `sun`, every sunset and sunrise on the way                                                                                                                                                                                                                                                                           |
| `get_surface`    | `route`; `from_km`, `to_km`                                                                                                                                                                                                           | `shares_pct` of each surface, and the stretches in route order                                                                                                                                                                                                                                                                                                              |
| `find_supply`    | `route`; `from_km`, `to_km`, `kinds` (water, shop and fuel unless given), `reach_m` (300 unless given, 1000 at most), `min_rank` (all unless given; from 1 to 4, and only places of this rank or above are listed), `open_at_arrival` | places of supply: kilometre, distance from the track, kind, name, place, rank, opening hours, arrival and whether open then; without those that are waypoints already                                                                                                                                                                                                       |
| `get_route_plan` | `route`                                                                                                                                                                                                                               | the route as the text GPeeks makes for the phone, in the language and units of the app                                                                                                                                                                                                                                                                                      |
| `estimate_with`  | `route`, and what `set_settings` takes                                                                                                                                                                                                | the times with other settings, and nothing changed: the settings tried, `totals` with them beside `current_totals`, every waypoint with a cut-off and its reserve, `dark` and `sun`                                                                                                                                                                                         |

### Changing

| Tool               | Takes                                                                                                                                                        | Does                                                                                                                                                                                                                                                                                                                                                                                                       |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `add_waypoints`    | `route`, `waypoints`: each with `km`, or `lat` and `lon`, or all three; `name`, `kind`, `cutoff`, `stop_s`, `note`, `hidden`, `ends_stage`                   | adds them; answers each with its `id` and its times. Start and finish need no waypoint of their own, since GPeeks shows both. A stage ends at a checkpoint, food, lodging, camping, ferry or transport unless `ends_stage` says otherwise; the last stage ends at the finish, and its cut-off is `cutoff` of `set_settings`. A place lying there, such as a hotel at the end, is a waypoint like any other |
| `update_waypoints` | `route`, `waypoints`: each with its `id` and what is to change                                                                                               | changes only what is given; `null` takes a cut-off, a stop or a note away; answers each as it was before and as it is after                                                                                                                                                                                                                                                                                |
| `delete_waypoints` | `route`, `ids`                                                                                                                                               | deletes them; answers each in full                                                                                                                                                                                                                                                                                                                                                                         |
| `set_settings`     | `route`; `start`, `cutoff`, `daynight`, `sport`; by bike `power`, `mass`, `bike`, `maxspeed`; on foot `flatspeed`, `climbrate`; `pause`, `fatigue`, `offset` | sets what is given, under the names of `gpeeks:settings` in [the file](file-format.md#the-settings-of-the-route); answers the settings before and now, and the new totals                                                                                                                                                                                                                                  |
| `set_notes`        | `route`, `notes`                                                                                                                                             | puts the text in the place of the notes on the route, all of them: to add a line, the old text is given with it. `null` or an empty text takes them away; answers the notes before and now                                                                                                                                                                                                                 |
| `set_name`         | `route`, `name`                                                                                                                                              | gives the route another name, the one `list_routes` and `get_overview` answer as `name`; an empty name is refused; answers the name before and now                                                                                                                                                                                                                                                         |
| `reverse_track`    | `route`                                                                                                                                                      | turns the track round: start and finish change places and every kilometre is counted from the other end. The waypoints keep their ids; the start, the cut-offs and the stops stay as they are set. Answers the new totals                                                                                                                                                                                  |
| `set_surface`      | `route`, `parts`: each with `from_km`, `to_km` and `kind` (`asphalt`, `compacted`, `gravel`, `cobbles`, `dirt`, `unknown`)                                   | puts that ground on those parts, over the matches or where there are none; of two parts that overlap the later counts. Answers the stretches of the parts before and now, and the new totals                                                                                                                                                                                                               |

### Showing

| Tool           | Takes                                                                                                                                                                                                                                                                                    | Does                                                                                                                                                                                                                                                                                                                                                                                                   |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `show`         | `route`, and one of: `from_km` and `to_km`; `waypoint`; `climb`; `descent`; nothing                                                                                                                                                                                                      | zooms the map and the profile to that part, to the waypoint (set off as by a click), to the climb or the descent; with nothing but the route, shows the whole of it again. It changes what the window shows and nothing of the route; it answers `display`                                                                                                                                             |
| `take_picture` | `route`; `of` (`map` unless given, or `profile`); and what `show` takes                                                                                                                                                                                                                  | takes a picture of the map or of the elevation profile, of that part, waypoint, climb or descent, or of the whole route. The picture is drawn by itself, always at the same size: the window is not zoomed. Answers `file`, the path of the picture on the Mac (the map a JPEG, the profile a PNG), `width_px` and `height_px`, `view`, `display`, and the picture itself. See [A picture](#a-picture) |
| `set_display`  | any of: `map` (`dark` for Apple Maps Dark, `light` for Apple Maps Light, `satellite`, `hybrid`, `osm` for OpenStreetMap, `cyclosm` for CyclOSM); `surface`, `climb_colours`, `descent_colours`, `average_gradient`; `km_markers`, `waypoints`, `climbs`, `descents` (each true or false) | sets the selected map and the switches of the display panel, as the user does; only what is given changes. It takes no route: these are settings of the app. Answers `before` and `display`, both in full. See [What the window draws](#what-the-window-draws)                                                                                                                                         |

The description an assistant is given of each tool and of each argument is in
`MCPTools.definitions`; `tools/list` answers it.

## The prompts

A prompt is a text the user picks in the assistant, which then stands in the
conversation as a message of theirs. The assistant is not told of the prompts
and cannot ask for one.

| Prompt         | Takes   | Asks the assistant                                                                                                                                                                       |
| -------------- | ------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `route_report` | nothing | to write a report on the route the user names, or else on the one in front: which tools to read first, what holds for every figure, the parts of the report in their order, and its form |

- **A prompt holds nothing of a route.** It names the tools to read, and what a
  report says comes from the rows every other answer comes from: no figure is
  given a second time. So `GPeeks --mcp` answers a prompt by itself, while
  GPeeks is not running too.
- **Every figure is one a tool answered.** The text has the assistant work out
  no time, no distance and no height, and say at the end what a tool could not
  tell, with the hint of the tool.
- **It names only tools that read**: `list_routes`, `get_overview`,
  `get_stages`, `get_waypoints`, `get_climbs`, `get_daylight`, `get_surface`,
  `find_supply`, and `get_section` for any other part. A report changes nothing.
- **What the user says comes first.** The parts and the form the text lists are
  for where the user has said nothing: their own structure, style and length,
  and the place the report goes to, are followed instead.
- **Two things in the text are the app's.** The language GPeeks is shown in is
  that of the report where the user has written nothing. Where GPeeks shows
  miles and feet the report has them too, converted by the assistant from the
  kilometres and metres of the tools, the one sum it is to do.

The text is in `MCPPrompts`; `prompts/list` and `prompts/get` answer it.

## The id of a waypoint

`get_waypoints` gives every waypoint an `id` such as `k3f-7`, and the tools that
change or show a waypoint take it.

- It is the waypoint's number in the window after a mark of three characters.
  The mark is another each time GPeeks reads the file: on opening, and on
  reading it anew after another program changed it.
- The numbers begin again with each reading, so without the mark an id from
  before would name another waypoint. With it, such an id is refused, with a
  sentence that says to ask `get_waypoints` again.
- For as long as the file is not read anew, an id holds through every change,
  the user's too.

## What a change does

- **It goes the way of a click.** A tool calls what the window calls, so the
  map, the profile, the lists and every time follow at once.
- **One call is one step of Undo**, whatever it changes: ten waypoints added are
  taken back together. The step is in the Edit menu as any other.
- **Reversing the track is no step of Undo**, by a tool as from the menu: a
  second `reverse_track` turns the route back. The steps before it stay, with
  their waypoints and surface turned too.
- **A part of the surface moves to whole stretches.** `set_surface` sets the
  [stretches](surface.md#ground-set-over-the-matches) whose middle lies in a
  part, so a part from 2.03 km to 2.97 km on stretches of 100 m becomes 2.0 km
  to 3.0 km. The answer has the stretches as they are. A route whose parts are
  all `unknown` has no surface.
- **No tool saves.** A change leaves the route as a change by hand does: with
  "Save all changes to the GPX file immediately" GPeeks writes the file within
  seconds, otherwise it stays unsaved until the user saves. Every answer of a
  changing tool says which: `autosave` and `unsaved`.
- **A read-only plan is not changed.** A file that a later GPeeks wrote can be
  [read-only](file-format.md#file-compatibility) in this one. The assistant can
  read such a route and set the display. A call that would change waypoints,
  notes, route settings, the name, the direction of the track or the surface is
  refused before anything changes.
- **The answer has what was before.** There is no tool to undo: an assistant
  takes a change back by setting the values of before again, or adding what it
  deleted, and the user with Undo.

## What the window draws

`set_display` is for the user who asks to see something that is switched off,
and for a picture that is to show one thing and not everything.

- **It is the display panel and the choice of map**, and nothing else of the
  settings: the map below the track, the three switches for the colours of the
  track with the one for the average gradient, and the four for the marks on it.
  A switch the panel leaves out for a route, such as those of the gradient on a
  track without heights, is set all the same and shows nothing there.
- **`display` says how it is**, in the answers of `get_overview`, `show` and
  `take_picture`: the selected map and every switch. So an assistant that is
  asked for a climb sees that the flags of the climbs are off, and turns them on
  first; the description of the tool says to.
- **It holds for the app**, as the switches do: for every window, and after the
  conversation. The description of the tool says to set back what was changed
  only for a picture, to `before` in the answer, and to leave what the user
  asked to see.
- **The surface** comes from saved matches or local maps. After the user removes
  the saved surface matches of a route, GPeeks does not look for them again
  until the route is opened again. Turning the surface display on again looks
  them up anew in the regional maps. Regional maps that are missing are
  downloaded only after the user agrees to it in the window.
- **A picture is drawn as the display says**, though not in the window: a
  picture of the map has the selected map and the switches as they are when it
  is taken. After a change to another map it waits for those tiles, a few
  seconds where none of them is on the Mac yet.

## A picture

`take_picture` is for a report that is to show the route and not only describe
it, and for the user to look at.

- **A picture is drawn by itself**, not taken of the window. So it has the same
  size each time, whatever the window of the route is like: small, hidden behind
  others, minimised, or on a screen smaller than the picture. And the window
  stays as it is: it is not zoomed, and nothing in it is marked.
- **The map is 2400 by 1600 pixels**, always: 1200 by 800 points with two pixels
  to the point, whatever screen the Mac has. It is a map of its own in a window
  that never comes onto the screen, which MapKit loads and draws all the same,
  and which says itself how many pixels a point has. On it is what the window
  has on its map: the selected map, the colours of the track, the flags of the
  climbs, the markers of the waypoints and the kilometre marks, as `set_display`
  sets them. The panels that float over the map in the window and the map's own
  controls are not in it. In its corner it says whose map it is, which the
  window says beside the map.
- **The profile is 2000 by 600 pixels**, always: 1000 by 300 points with two
  pixels to the point. It has the figures of the part and the profile below
  them, with the colours and marks of the window and without its switches, and
  is the same whether the panel is open or shows the stages.
- **The sizes are set in one place**, `RoutePicture.mapSize`, `profileSize` and
  `scale`; the description of the tool names the pixels that follow from them.
  No argument changes them.
- **What it shows is what `show` would zoom to**: a part as given, a climb or
  descent with 35 % of its length to either side, a waypoint with 2.5 km of the
  track to either side and its marker set off. `view` in the answer is that
  part, left out for the whole route.
- **It waits for the map.** The map loads and draws; the picture is taken when
  MapKit has drawn its map to the end and nothing on it has changed for 0.6
  seconds, about a second and a half in all where the map is on the Mac already.
  After 15 seconds without that the answer is an error that says to ask again.
- **It writes a file**, the one tool that does: into the folder
  `GPeeks Pictures` among the temporary files, which the system clears by
  itself. The name says the route, what the picture is of and the part, as in
  `tour-map-km-45.0-68.3.jpg`. The same picture asked for again takes the place
  of the one before. An assistant that can read the files of the Mac, or hands
  the path to another program there, has the picture by its path.
- **The map is a JPEG, the profile a PNG.** As PNG a map is between one and
  eight megabytes, by what is on it, and the programs of assistants refuse an
  answer that large; as JPEG at nine tenths of the full quality
  (`RoutePicture.mapQuality`) it is between half a megabyte and two, and on a
  map the difference is not seen. The profile stays a PNG: it is a tenth of a
  megabyte, and its letters and lines stay as sharp as they were drawn.
- **The same picture goes back with the answer**, as an image beside the text:
  the file, byte for byte. GPeeks makes it no smaller for the program that asks:
  a picture has one size and one quality, and what a program does with an answer
  of a megabyte or two is its own matter.
- **A picture is no source of figures.** What it shows the other tools say
  exactly; the description of the tool says to take the figures from them.

## What it does not do

- Open, close or save a file: it works on the routes that are open.
- Replace the heights of the track or the track itself: that is for the menus.
  Replacing the heights cannot be undone and fetches them from the network.
- Change the settings of the app beyond what the window draws (`set_display`):
  units, the width of the line, what counts as a climb, the rider and the bike
  of a route without settings, saving by itself.
- Download map data, or look for places further than the 1000 m GPeeks looks.

## The protocol

- GPeeks speaks MCP as it is opened with `initialize`, in the revisions
  `2025-11-25`, `2025-06-18`, `2025-03-26` and `2024-11-05`. It answers with the
  revision asked for where it is one of these, and with the newest otherwise.
- It answers `initialize`, `ping`, `tools/list`, `tools/call`, `prompts/list`
  and `prompts/get`, and has the capabilities `tools` and `prompts` and no
  other. Neither list changes while it runs. A notification gets no answer. Any
  other method is answered with the error −32601: a client of a later revision,
  which asks `server/discover` first, falls back to `initialize` on that.
- A tool that could not be carried out answers `isError` with its sentence, not
  an error of the protocol; that is kept for a call of an unknown tool and for
  an unknown prompt (both −32602), and for what is no JSON-RPC.
- A prompt is answered as one message of the user, a text.
- Every tool has `readOnlyHint`, and `openWorldHint` false, since the tools work
  on the routes open in GPeeks only. Those that change have `destructiveHint`:
  false for `add_waypoints`, `show`, `take_picture` and `set_display`, true for
  the others.
- The answer of a tool is one text; `take_picture` has an image after it,
  `image/jpeg` for the map and `image/png` for the profile.

As of December 2026, Claude Desktop opens with `initialize` and the revision
`2025-11-25`.

## Code reference

`MCPServer` (`Sources/GPeeks/MCPServer.swift`) is the protocol and
`GPeeks --mcp`. `AgentSetup` (`AgentSetup.swift`) makes the extension for Claude
Desktop, a `.mcpb` file with a manifest and a script that starts the app, and
the entry for a configuration by hand; `AgentSetupTests` has both. The manifest
lists neither tools nor prompts and says that the server names both
(`tools_generated`, `prompts_generated`). `MCPPrompts` (`MCPPrompts.swift`) is
the prompts. `MCPTools` and `AgentAccess` (`MCPTools.swift`) are the tools and
the setting with its socket. `LineSocket` (`LineSocket.swift`) is the socket,
which the test app uses too. The rows a tool answers with are built in
`RouteInfo.swift`, the times in `RouteTimes.swift`. `DisplaySetting`
(`ContentView.swift`) is the switches of the display panel by the names an
assistant knows them by. `RoutePicture` (`RoutePicture.swift`) takes the
pictures: the map with `MapContainer.picture` in `MapView.swift`, the profile
from `ElevationPanel`.

A tool is tested without a window and without a socket: `MCPToolsTests` calls it
on a model and reads the JSON, `MCPServerTests` gives the protocol its lines. A
new tool, or a new argument, gets its tests there, its row here, and its
description in `MCPTools.definitions`. `MCPPromptsTests` reads the text of a
prompt: that every tool it names is there and only reads, so a tool that is
renamed cannot stay behind in it. The display is read and set in settings of the
test's own, so that none of the app's is touched. `RoutePictureTests` has the
files of the pictures, the profile, and the map a picture is taken of: its size,
the part it shows, and that the model stays where the window is.
`MapUpdateTests` has that the flags and markers are in a picture of the map.
That the map is waited for and how a picture looks is tried in the test app:
`just mac ui tool take_picture '{"route": …}'` calls a tool as an assistant
does.
