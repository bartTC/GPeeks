# GPeeks

A macOS app for looking at GPX routes of long-distance and multi-day adventures, before the
ride: where it climbs, where there is water, when it gets dark, and whether the cut-off at the
next checkpoint holds.

![The window of GPeeks with a route of 306 km on the map, its rest stops with their cut-off times in a list beside it, and the elevation profile below.](Screenshots/en/overview.png)

GPeeks is not a GPX editor. It draws no routes and moves no track points, and that is on purpose:
there are many good GPX editors and route planners, and each tool should do what it does best.
They find a way from one place to another. GPeeks is made for what comes after, on long
distances, multi-day tours and endurance events: planning your days and nights on that way.

For an ultra event the organiser usually hands out the route, and then everyone sits down and
works out the rest alone. GPeeks does that work with you, faster and the same way every time:
where day turns to night on the route, where you stop and for how long, and when you reach each
checkpoint.

Set your pace and your stops against the cut-off times, and you see whether you still arrive in
time, or whether the stops have to get shorter or the pace higher. It is the plan of the whole
tour, from the start to the finish.

GPeeks has not been published yet.

## What it shows

- **The route** on a map (Apple's maps, OpenStreetMap or CyclOSM), coloured by gradient or by surface.
- **The elevation profile**, with climbs and descents found in it, numbered and categorised.
- **Waypoints**: checkpoints, food, water, lodging and the like, with a cut-off time and a planned
  stop. They are saved in the GPX file so that a Hammerhead Karoo shows them too.
- **A time estimate** from power, weight and bike, or for a route on foot (hiking, running) from a speed on the flat, and from it the time of day at every place of
  the route, the reserve before each cut-off, and the parts ridden at dusk and at night.
- **Stages**: the route cut at the waypoints where the rider stops, as a table.
- **The surface** and **places of supply** (water, shops, petrol stations, food, lodging) along
  the route, from OpenStreetMap, with opening hours checked against the time of arrival.
- **A cue sheet**: the route as a text to take along on the phone.

## What it does not do

GPeeks plans no routes, records no rides and talks to no device. It has no account and no server
of its own: the GPX file is the only thing it keeps of a route, and the file never leaves the Mac.

## Building it

GPeeks needs macOS 14 or later. It is a Swift package with no dependencies and builds with the
Xcode command line tools alone (`xcode-select --install`); there is no Xcode project. The recipes
are run with [`just`](https://just.systems) (`brew install just`).

```sh
just run              # builds GPeeks.app, and opens it
just run route.gpx    # the same, with a file
just test             # the tests
just                  # lists every recipe
```

Without `just`: `Tools/build.sh`, then `open GPeeks.app`. The app icon is only compiled where
full Xcode is installed; without it the app has the generic icon.

## Documentation

For working on the code:

- [CONTRIBUTING.md](CONTRIBUTING.md): building, testing, the test app, the rules for a change.
- [Architecture](Documentation/architecture.md): how the code is laid out and why.
- [Decisions](Documentation/decisions.md): what was decided against, and the reason.
- [Glossary](Documentation/glossary.md): the words the code and the interface use, in English and German.
- [Translating](Documentation/translating.md): how texts are translated and how a language is added.

How the numbers come about:

- [Distance, ascent and climbs](Documentation/distance-and-climbs.md)
- [Time estimate](Documentation/time-estimate.md)
- [Times of day, daylight and stages](Documentation/times-and-daylight.md)
- [Elevation data](Documentation/elevation-data.md)
- [Surface](Documentation/surface.md)
- [Places of supply and opening hours](Documentation/supply.md)

The file, the Mac and the network:

- [The GPeeks file format](Documentation/file-format.md) and [reading and writing the GPX file](Documentation/reading-and-writing-gpx.md)
- [Hammerhead Karoo: waypoint types](Documentation/karoo-poi-types.md)
- [Data on the Mac and on the network](Documentation/data-on-disk.md)
- [External services](Documentation/external-services.md) and their terms
- [Known issues](Documentation/known-issues.md)
