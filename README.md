# GPeeks

A macOS app for looking at GPX routes of long-distance and multi-day adventures,
before setting off: where it climbs, where there is water, when it gets dark,
and whether you are on track for the cut-off at the next checkpoint.

![The window of GPeeks with a route of 306 km on the map, its rest stops with their cut-off times in a list beside it, and the elevation profile below.](Screenshots/en/overview.png)

GPeeks is not a GPX editor. It draws no routes and moves no track points, and
that is on purpose: there are many good GPX editors and route planners, and each
tool should do what it does best. The route comes from the organiser of your
event, or from the planner you like to draw in. GPeeks is made for what comes
after, on long distances, multi-day tours and endurance events.

Your plan is the waypoints on that route: checkpoints, stops, a place to sleep,
food and water. For each one GPeeks says when you are there, whether it is day
or night, and how much time is left before the cut-off. Move a stop or change
your pace, and everything after it is worked out again.

The plan is kept in the GPX file itself. The same file goes onto your bike
computer, and on a Hammerhead Karoo each waypoint arrives with a symbol the
Karoo knows: food as food, water as water, a place to sleep as lodging.

Download the newest version from the
[releases page](https://github.com/bartTC/GPeeks/releases/latest): open
`GPeeks.dmg` and drag GPeeks into your Applications folder. To build it
yourself, see [Building it](#building-it).

GPeeks uses Apple Maps by default. See the
[privacy policy](https://gpeeks.app/go/privacy) for details.

GPeeks is free. Its only official sources are [gpeeks.app](https://gpeeks.app)
and this repository. A copy you paid for, or got anywhere else, is not from this
project.

## What it shows

- **The route** on a map (Apple's maps, OpenStreetMap or CyclOSM), coloured by
  gradient or by surface.
- **The elevation profile**, with climbs and descents found in it, numbered and
  categorised.
- **Waypoints**: checkpoints, food, water, lodging and the like, with a cut-off
  time and a planned stop. They are saved in the GPX file so that a Hammerhead
  Karoo shows them too.
- **A time estimate** from power, weight and bike, or for a route on foot
  (hiking, running) from a speed on the flat, and from it the time of day at
  every place of the route, the reserve before each cut-off, and the parts
  covered at dusk and at night.
- **Stages**: the route cut at the waypoints where the athlete stops, as a
  table.
- **The surface** and **places of supply** (water, shops, petrol stations, food,
  lodging) along the route, from OpenStreetMap, with opening hours checked
  against the time of arrival.
- **Notes** on the route as a whole, in plain text, kept in the GPX file.
- **A route plan**: the route as a text to take along on the phone.
- **Pictures**: the map or the elevation profile as a picture file, always at
  the same size, of what the window shows.
- **Quick Look**: the route on the map with its waypoints, for a GPX file
  selected in the Finder, at the space bar.

## What it does not do

GPeeks plans no routes, records no tracks and talks to no device. It has no
account and no server of its own: the GPX file is the only thing it keeps of a
route, and the file never leaves the Mac.

## Before you rely on it

GPeeks is a planning aid. Times are estimates. Surface, places of supply and
opening hours come from OpenStreetMap and may be wrong or out of date. You
decide, and you are responsible for your route and your safety.

## Building it

GPeeks needs macOS 14 or later. It is a Swift package with no dependencies and
builds with the Xcode command line tools alone (`xcode-select --install`); there
is no Xcode project. The command menus use [just](https://just.systems) 1.60 or
later and [just-more](https://pypi.org/project/just-more/). Install both once
and check that the shell finds `just-more`.

```sh
brew install just uv
uv tool install just-more==0.3.0
just-more --version      # just-more 0.3.0
```

If the shell cannot find `just-more`, run `uv tool update-shell` and open a new
terminal. Run the following commands from the repository root.

```sh
just                     # show the main menus
just help                # list commands with arguments and descriptions
just default --tree      # show the complete command tree
just mac run             # build and open GPeeks.app
just mac run route.gpx   # open a particular file
just mac test            # run Swift tests
```

Without `just`: `Tools/build.sh`, then `open GPeeks.app`. The app icon is only
compiled where full Xcode is installed; without it the app has the generic icon.

For the web projects, see the setup and test instructions for
[Companion](Companion/README.md) and the [website](Website/README.md).

## Documentation

### File formats

- [The GPeeks file format](Documentation/file-format.md): the GPX extensions
  that hold a plan, for the Mac app, Companion and the skill alike.
- [The FIT course for a Garmin Edge](Documentation/fit-course.md): what the
  export for the device writes beside the GPX file.

### GPeeks for Mac

#### Calculations

- [Distance, ascent and climbs](Documentation/distance-and-climbs.md)
- [Time estimate](Documentation/time-estimate.md)
- [Times of day, daylight and stages](Documentation/times-and-daylight.md)
- [Elevation data](Documentation/elevation-data.md)
- [Surface](Documentation/surface.md)
- [Places of supply and opening hours](Documentation/supply.md)
- [Time breakdown of routes](https://gpeeks.app/docs/time-breakdown/)

#### Files and services

- [Opening and saving a GPX file on the Mac](Documentation/reading-and-writing-gpx.md)
- [Data on the Mac and on the network](Documentation/data-on-disk.md)
- [GPeeks and an AI assistant: the MCP server](Documentation/mcp-server.md)
- [External services](Documentation/external-services.md) and their terms

### GPeeks Companion

- [How Companion handles GPX files](Documentation/companion.md)
- [Speed and moving time](Documentation/companion-speed.md)
- [GPS positions and waypoint detection](Documentation/companion-gps.md)
- [Ride progress and finish detection](Documentation/companion-progress.md)
- [Arrival times, breaks and daylight](Documentation/companion-timing.md)
- [Rendering and performance](Documentation/companion-performance.md)
- [Alarm requests and iPhone shortcuts](Documentation/companion-alarms.md)
- [Local storage, offline use and external services](Documentation/companion-data.md)
- [Companion replay](https://gpeeks.app/docs/companion-replay/)

### Device Compatibility

- [Device compatibility tests](Documentation/device-tests.md)
- [Garmin Edge](Documentation/garmin-edge.md)
- [Hammerhead Karoo](Documentation/hammerhead-karoo.md)

### More topics

#### Changelog

- [GPeeks for Mac](CHANGELOG.md)
- [GPeeks Companion](CHANGELOG.md#companion)
- [GPeeks Skill](CHANGELOG.md#skill)

#### Decisions and limitations

- [Decisions](Documentation/decisions.md): why GPeeks and Companion handle route
  data, time estimates and privacy the way they do.
- [Known issues](Documentation/known-issues.md): how limitations in the Mac app
  and Companion affect plans, forecasts and GPS positions.

#### For working on the code

- [CONTRIBUTING.md](CONTRIBUTING.md): building, testing, the test app, the rules
  for a change.
- [Architecture](Documentation/architecture.md): how the code is laid out and
  why.
- [Glossary](Documentation/glossary.md): the words the code and the interface
  use, and what they mean.
- [Translating](Documentation/translating.md): how texts are translated and how
  a language is added.

## Licence

Copyright © 2026 Martin Mahner.

GPeeks is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. GPeeks is distributed in the hope that it will be useful, but without
any warranty; without even the implied warranty of merchantability or fitness
for a particular purpose. See [LICENSE](LICENSE) for the full terms.

Not everything in the repository is under that licence:

- The name GPeeks and the app icon are not licensed at all, so that nothing else
  can be passed off as GPeeks: see [TRADEMARKS.md](TRADEMARKS.md).
- [`Contrib/Skills`](Contrib/Skills), the skill for an assistant with its two
  scripts that write the file format, is under the MIT License, so that any
  program may write the format.
- The pictures of the app, in [`Screenshots`](Screenshots) and on the website,
  show maps of Apple and of OpenStreetMap contributors. Those stay under the
  terms of their makers.

GPeeks is an independent project. It is not affiliated with or endorsed by the
makers of the devices, apps and services it names, and their names belong to
them: see [TRADEMARKS.md](TRADEMARKS.md).

The person responsible for GPeeks is named in the
[legal notice (Impressum)](https://gpeeks.app/legal-notice/).
