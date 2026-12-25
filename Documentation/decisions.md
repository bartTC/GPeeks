# Decisions

What GPeeks does differently from what one would expect, and the reason. A
decision is written down here when somebody reading the code would otherwise ask
why, or undo it.

The first decisions explain visible behaviour: how a plan travels, what saving
preserves, what hiding a waypoint means, and how map data and opening hours are
handled. Build and testing choices follow. For the implementation layout, see
[Architecture](architecture.md).

## Compatibility depends on the plan in the file

Two files from the same release can require different support. An older reader
can still use an ordinary plan. A new field may be safe to ignore for
calculations but disappear when an older writer rebuilds the settings. Separate
[reader and writer levels](file-format.md#file-compatibility) allow that plan to
open without risking the field on save. A reader that cannot interpret the plan
stops before replacing the current route.

Each writer records the lowest levels needed for the data it saves. This lets an
installed reader recognise a future requirement without a list of future app
versions or a network request. The declaration must reach readers before the
first incompatible change.

## Surface matches travel with the plan

The same route can take longer on rough ground. Saving the matched classes lets
Companion reproduce the Mac estimate offline without regional maps. A track can
have no recorded point on a calculation stretch. Ranges in metres cover those
stretches and keep long runs of the same class short in the file.

A [track checksum](file-format.md#saved-surface) catches changes such as an
older editor reversing a loop without updating its surface. The length and
endpoints alone could still match. Heights are independent of the ground, so
replacing elevations keeps the saved matches.

## Update checks stay separate from installation

Every installation requests the same static version file. The Mac compares the
release with the installed version, operating system and any GPX requirements. A
file can still be checked offline, and the website never needs to know which
file or version triggered the request. A newer release may still lack the reader
or writer the plan needs.

The website builds a short history from the same published releases as the
download page. The Mac displays that document with JavaScript disabled and keeps
the download action in native code. Opening the download page leaves the
decision to fetch and install the disk image with the user.

## The settings of a route are in its file

Start time, day and night, the sport, rider and bike are saved in the GPX file
(`gpeeks:settings`), not with the app: the file opens again as it was left, and
it is the only thing GPeeks keeps of a route. There is no library of routes and
no database.

## The notes on a route are no `<desc>`

GPX has a place for a text about a file, the `<desc>` of `<metadata>`, and other
programs fill it: a route planner with a description of its own, an event with
that of its course. The notes are the athlete's, and may be nobody else's
business, so they are kept apart in an element of GPeeks' own (`gpeeks:notes`):
what another program wrote stays as it is, as everywhere in the file, and no
program shows the notes as the description of the route. They are plain text.
How it is set is for whatever shows it; the route plan writes it line by line.

## An assistant asks the running app, and no file is kept for it

An assistant that plans stops needs the times, the night and the stages that
GPeeks works out, and nothing it could read from the GPX file alone gives them.
GPeeks is a server of the Model Context Protocol for that: the assistant asks
the app that is running, one tool for each part of a route, and what it changes
goes through the same model as a click, so the user sees it on the map at once
and can undo it. A file with these numbers beside the route would be a second
state to keep in step with the window, and one that says nothing of changes not
yet saved. There is no command line mode that works them out without a window
either: the app is open in almost every case, and a second GPeeks working on the
same file beside it would only get in the way. Without the app, the skill in
`Contrib/Skills/gpeeks` changes the GPX file itself. The tools are in
[GPeeks and an AI assistant: the MCP server](mcp-server.md).

## A report is a prompt that names the tools, and no tool that gives the data again

An assistant can write the document an athlete keeps of a route: the figures,
the way, and what to watch out for. For that GPeeks gives it a prompt, a text
the user picks, which names the tools to read and the parts of a report, and
holds nothing of a route. A tool that answered everything for a report in one
piece would give every figure a second time, with a description and tests of its
own, and a long route does not fit into one answer: no list is longer than 200
rows. The route plan GPeeks writes itself is not the report either: its form is
fixed, while an assistant can follow the structure the user wants, write for the
place the report goes to, and say what matters on this route.

It has a price. A prompt reaches the assistant only when the user picks it: one
asked for a report in the user's own words writes it without these rules. And
the assistant copies the figures, and may copy one wrongly; the route plan is
GPeeks' own text, the same each time.

## GPeeks draws the pictures of a route itself, at a size of their own

An assistant can ask for a picture of the map or the profile, to put into a
report. The system's way to a picture of a window, ScreenCaptureKit, asks the
user to let GPeeks record the screen, for a picture of its own window. So the
map view draws itself into a bitmap, which gives the map and the track, and the
flags and markers, which that leaves out, are drawn into it one by one where
they stand. MapKit's own snapshots were not taken: they have Apple's map only,
without the OpenStreetMap tiles and without anything GPeeks puts on the map.

At first the picture was of the map in the route's window. It then was as large
and as wide as that map happened to be, a flat strip in a small window, there
was none of a window behind others, and every picture zoomed the window the user
was looking at. So a picture has a map of its own, made for it and gone after:
the same view the window has, in a window that never comes onto the screen.
MapKit loads and draws a map there, also one larger than the screen. What it
does not always do there is say that the map has come to rest, which is when the
kilometre marks and the labels are thinned out; the picture has that done itself
before it is taken. The profile is drawn anew too, and reads its part from the
model, which is at that part only while the profile is drawn.

The size is fixed and no argument: 2400 by 1600 pixels for the map, 2000 by 600
for the profile. A report wants its pictures alike, and an assistant would have
to choose well each time. The pixels do not follow the screen of the Mac either:
the window of the picture's map says that a point has two, and MapKit draws for
that many. The three numbers are in one place in `RoutePicture`, should the
pictures ever be wanted larger.

The picture goes two ways, since assistants differ in what they can reach. One
is in the answer itself: an assistant whose program keeps the pictures of an
answer can put that one into a document. The same picture is also a file, for an
assistant that can read the files of the Mac or hands the path to another
program there. The file is among the temporary files: no tool writes where the
user keeps things.

The picture in the answer is the file, as it is. Twice it was made smaller for
the program that asks, first to a JPEG of 1024 pixels, then to whatever fitted
into 700,000 bytes, after reports that Claude Desktop refuses the answer of a
tool above 1 MB. Both went: there are several such programs, each changes from
week to week, and a limit taken from one of them is wrong for the next and soon
for the same; another refused a map above 4 MiB a day later. GPeeks gives a
picture at one size and one quality; what a program makes of it is that
program's matter.

The map is a JPEG at nine tenths of the full quality, the profile a PNG. As PNG
a map with much on it was 6 to 8 megabytes, and no program took it; as JPEG it
is under 2, and on a map the loss is not seen. That is a choice of the kind of
file for every picture of a map, the one in the file and the one saved from the
menu too, and no limit of a program. WebP was looked at: macOS reads it and does
not write it, and GPeeks has no library of others. HEIC and AVIF it writes, and
they are lighter still, but the programs of assistants do not take them. The
profile is a tenth of a megabyte as PNG, and its letters stay sharp.

The athlete saves the same pictures from the File menu (Save Picture, Map or
Profile). It is the one function, at the size of an assistant's picture and with
the display as it is set, and it shows what the window shows. For the map that
is what the map has on it: where the athlete has moved or zoomed it by hand,
that part of the world, and else the part the window is zoomed to or the whole
route. At first only the zoomed part counted, and a map zoomed in by hand gave a
picture of the whole route: nobody keeps in mind what was last clicked, the map
is what is seen. The picture has another shape than the map of the window, so it
shows all of that map and more at two of its sides. The profile goes by the part
the window is zoomed to, as the profile of the window does. The place is asked
for before the picture is drawn, since the map takes a moment to load.

## An assistant sets what the window draws, and no other setting of the app

At first no tool changed a setting of the app. That held until an assistant
could show a part of the route and take its picture: asked for a climb, it
zoomed there, and the flags of the climbs were off, or the picture of the whole
route had eighty markers of waypoints on it. So `set_display` sets what the
display panel and the choice of map set, and every answer that shows something
says how these are.

They are settings of the app and stay as an assistant leaves them. Arguments of
`take_picture` that hold for one picture and spring back were looked at and not
taken: "show me the surface" could not be asked for with them, and there would
be two ways to say how a route is drawn. Instead the answer has what was before,
and the description of the tool says to set back what was changed for a picture
only.

Units, the width of the line and what counts as a climb stay the user's. They
change what every figure and every window says, and nothing an assistant is
asked to show needs them.

## The GPX file is written as text, not as a document

Saving takes the text of the file on disk and replaces only the `<wpt>` elements
and GPeeks' own elements, so that what other programs wrote stays as it was,
down to the indentation and the digits of the numbers.
[Reading and writing the GPX file](reading-and-writing-gpx.md) says why no
parser writes the file, and what that costs.

## A hidden waypoint is no `<wpt>`

A GPS device shows every `<wpt>` it finds. A waypoint that is hidden is
therefore moved into an element of GPeeks' own in `<metadata>`
(`gpeeks:hidden`), unless the setting says that the device is to get all of
them. What that costs is in [Known issues](known-issues.md).

## OpenStreetMap data is read on the Mac

The surface and the places of supply could be asked of a server that searches
OpenStreetMap. The server would then learn the route. GPeeks downloads the whole
extract of each region the track runs through instead, and reads it itself:
Geofabrik learns which regions, not the track. The price is the download, from
some ten megabytes to more than a gigabyte for each region, for which GPeeks
asks first.

## An opening hours text is read wholly or not at all

`OpeningHours` reads days of the week with times, `off` and `24/7`. Whatever
else is in the text makes the whole text unreadable, and the place then counts
as "unknown": nothing is claimed that may be wrong. An athlete who finds a shop
closed that GPeeks called open has been let down more than one who was told that
GPeeks does not know.

## Results that are slow to find are kept, by what the track looks like

The surface and the places found for a track are kept in the caches folder under
a name made of the number of points, the length and the first and last point. A
file that is moved, renamed or saved again still finds them; a track that is
replaced by another does not.

## Background file work keeps explicit save decisions predictable

Opening and watching GPX files parse them on a worker queue. Automatic saves
write an immutable snapshot on a serial queue, including the route's time zone
and the chosen waypoint target. A generation prevents an older read or geocoder
callback from updating another document. File and window transitions cancel work
through one cleanup routine.

An edit made during an automatic save remains dirty until a later write includes
it. Explicit saves and discard decisions join an active writer first; they
remain synchronous so a failed save cannot silently become permission to close.
This is a targeted change to the costly file operations, not a rewrite of the
window model.

`just benchmark-file file.gpx` measures parsing and writing separately in a
release build without changing the source. A synthetic route with 200,000 points
and 20 waypoints measured about 0.42 s to read and 0.35 s to write on 10
December 2026, including portable namespace capture. These are local timings,
not a guarantee for other files or disks.

## The toolbar is AppKit's, not SwiftUI's

The toolbar of a window is an `NSToolbar` with a delegate of GPeeks' own
(`WindowToolbar`), the same thing the Finder has. The user moves every item,
takes it out, and puts in fixed and flexible spaces as often as wanted; the
system keeps the arrangement, and all windows share it.

SwiftUI's `.toolbar(id:)` is laid over an `NSToolbar` too, but keeps a list of
its own of what stands in it. It offers only the spaces the code names, and when
the user clicks Done it brings the toolbar back to its list: a space dragged in
was shown while arranging and gone afterwards. It also measures an item once, so
that the name of a file needed a view made anew for every name. None of this can
be set right from outside, so the toolbar is not made with it.

What it costs: the items are written in AppKit, and the panels under two of them
(supply, the name of the track) are popovers of AppKit's that hold a SwiftUI
view. Everything else in the window stays SwiftUI.

## ⌘1 to ⌘3 switch the panels, and the maps have ⌥

The plain digits show and hide the three panels around the map, in the order of
the View menu: ⌘1 the display panel, ⌘2 the side panel, ⌘3 profile and stages.
The five maps have the same digits with ⌥, ⌥⌘1 to ⌥⌘5, in the order of the
toolbar's menu.

Apple's own apps mostly have it the other way round: ⌘ and a digit chooses one
of several views of the content (Finder, Calendar, Maps), and Preview has ⌘1 to
⌘3 for how the pages are shown and ⌥⌘1 to ⌥⌘6 for its sidebar. That is a habit
and no rule, and Xcode has the digits on its navigators. What decided it is that
the easiest keys go to what is done most: a panel is shown and hidden many times
while a route is looked at, the map is chosen once.

Not ⇧ for the maps: ⇧⌘3 to ⇧⌘5 take pictures of the screen in every app. And no
second key for a panel beside its digit (the side panel had ⌃⌘I, profile and
stages ⌥⌘P): an entry of a menu shows one key.

What it costs: who comes from Apple Maps presses ⌘1 for the map and hides a
panel.

## The descents and the waypoints off the track are folded away below their lists

The Grades tab of the side panel lists the climbs, the Waypoints tab the
waypoints on the track. Below each is the part that is looked at less: the
descents, and the waypoints off the track, under a heading with their number
that folds them away or out. Both are folded away until the heading is clicked,
or one of their entries on the map or above the profile. They then stay as they
are, in every window and for every file, as a list folded in the Finder does.

Climbs and descents were two lists behind a switch above the thresholds. The
switch looked as if the thresholds were those of the list chosen; they hold for
both.

Not done: a part that folds away again by itself once nothing in it is set off
(rows would move under the mouse), and a state of its own for each file (a list
would fold with every file opened, whatever the user did before).

What it costs: with many climbs the heading of the descents is far down the
list.

## No Xcode project, and nothing that needs full Xcode

GPeeks is a Swift package that builds and tests with the command line tools
alone. Three things follow from that:

- **No `@State`.** It is a macro whose compiler plugin comes only with full
  Xcode. State is in `ViewerModel` or in `@AppStorage`.
- **Swift Testing, not XCTest**, which needs full Xcode as well.
- **The app is put together by a script.** `Tools/build.sh` copies the binary,
  `Info.plist` and `Resources` into `GPeeks.app` and signs it. The app icon is
  compiled only where `actool` is, which comes with full Xcode; without it the
  app has the generic icon.

## A release is one commit and its tag

`just release 1.0` writes the version once, in one commit: the section `[1.0]`
of the changelog and the version in `Info.plist`, with the tag `v1.0` on that
very commit. The tag pushed to GitHub builds, notarizes and publishes it
(`.github/workflows/release.yml`), and the workflow commits nothing. So the code
says which version it is, a build made by hand calls itself what the release is
called, and code, changelog and download cannot disagree. A tag set by hand,
with the changelog or `Info.plist` forgotten, is caught by the workflow, which
compares the three before a Mac is started.

Tried first and dropped: the version in the tag alone, written into the app at
the build. Nothing could be forgotten, but `Info.plist` said 0.1 for good, while
something else was released. The build number is still not written down: it is
the number of commits, counted at the build, since a commit cannot hold its own
place in the history.

`just release` shows what was made and asks before it pushes: once the tag is on
GitHub, the release is on its way.

The text of the release is the section of that version in `CHANGELOG.md`, not
the list of commits GitHub can write: the changelog is written for the people
who use GPeeks, the commits for the people who work on it. The section is taken
by its version, not as the newest one. Above it is a sentence on which file to
download and where to put it, for somebody who has never been on a page of
GitHub. The lines of an entry are joined: GitHub breaks the text of a release
where the file wraps.

The tests are a job of their own, the workflow that runs at every push, called
by the release: there is one list of what is tested, and a release runs it once.
Pushed together, `main` and the tag still start it twice, once for each; looking
up the other run to save four minutes was not worth a release that waits on a
run that was cancelled.

The app is built for Apple silicon and Intel, since macOS 14 still runs on Intel
Macs. It is signed with a Developer ID and notarized, so that it opens from a
download without a detour through System Settings. That needs the hardened
runtime, which blocks Apple Events: `GPeeks.entitlements` allows them, for
sending a route plan to Notes.

The download is a disk image, `GPeeks.dmg`, with the app beside a link to the
Applications folder: it shows what to do with it, which a zip in the Downloads
folder does not. `hdiutil` makes it, so it needs no tool. It costs a second
round at the notary service: the app first, so that the copy in the image has
its ticket and opens without the network, then the image. The file has no
version in its name, so that one address is the newest disk image after every
release: `releases/latest/download/GPeeks.dmg`.

Its window has the ink and the contour lines of the dashboard, and between the
two icons the arrow of the website. A window is a picture and a `.DS_Store`, in
which the Finder writes down its size, the places of the icons and the picture.
Both are in `Shared/Mac/dmg` and are only copied into the image at a release:
`just dmg-window` makes them, on a Mac with a display, where the Finder arranges
the window of a throwaway image once. So a release needs neither a tool that
writes a `.DS_Store` nor the Finder on a Mac at GitHub, in the job that holds
the Developer ID. The picture is drawn by a script and made with `sips`, which
knows no `stroke-opacity`: the lines have the colours that white at 5.5 % and at
11 % gives on the ink.

The Finder writes the names of the icons in black wherever a window has a
picture, in dark mode too: it treats such a window as a light one. That is not
documented by Apple; the makers of DropDMG and DMG Canvas say so, and macOS 27
does it. On the ink the names could not be read, so the picture has a white
rounded box behind each. Not known: whether a Mac with macOS 14 or 15 shows the
picture of a window the Finder of macOS 27 arranged; there are reports that it
does not. Without the picture the window is a plain one, the names can be read
and the app can be dragged all the same.

The last job has Cloudflare build the website anew, by a deploy hook of Workers
Builds: the release is on GitHub only when the workflow ends, minutes after the
push of `main` built the site, so a site that reads anything of the newest
release would be a release behind. What the site shows of it is the site's own
business; the job only starts the build.

Not done: the Mac App Store. Its sandbox would cut off the map data in
Application Support and the socket the MCP server uses.

## No dependencies

The package has none. What a library would have brought is written out where it
is needed, and only as far as it is needed: the reader for OpenStreetMap's PBF
format (`OSMFile`), the reader for `opening_hours` (`OpeningHours`), the
position of the sun (`Sun`), the tile renderer.

## A test app beside the app

What only shows in a window is tried in `GPeeksTest.app`, which is another app
to the system: its own settings, in the background, with its mouse events in its
own queue. So a test cannot change the settings or the recent files of the
GPeeks the user works with, and never sends a click into whatever is in front.

## Fixtures are made up

No recorded ride and no file of an event is in the repository. Every fixture is
written by `Fixtures/make.py` from a description, so that each number a test
expects can be worked out by hand.
