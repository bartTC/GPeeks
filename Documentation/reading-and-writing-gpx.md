---
summary: >-
  How GPeeks for Mac opens a GPX file and saves changes back into it: what a
  save changes, what it leaves as it was, and how the text of the file is
  patched.
---

# Opening and saving a GPX file on the Mac

GPeeks for Mac saves a plan into the GPX file the route was opened from. This
article follows the file through the app: what opening takes from it, what a
save changes, and how the writer patches the text. What the elements and
attributes mean, and the rules that hold for every reader and writer, are in
[The GPeeks file format](file-format.md). Known limitations of saving are in
[Known issues](known-issues.md).

## What a save changes

A save brings up to date what GPeeks owns in the file:

- the `<wpt>` elements, with the waypoints as the app holds them
- GPeeks' own elements in `<metadata>`: the hidden waypoints, the settings of
  the route, its notes, its title, the available surface matches and the
  compatibility declaration
- the encoding: a file in an encoding that the system knows by the name in its
  XML declaration, such as UTF-8, ISO-8859-1, Windows-1252 or UTF-16, is saved
  as UTF-8, with `encoding="UTF-8"` in the declaration

Of the track only three things are ever changed, and only when asked for: its
direction (Reverse Track), its heights (Replace Elevation Data, or heights
fetched for a file that had none) and its name (Rename).

Everything else stays as it was:

- the original `creator` and the time in `<metadata>`
- the track: points, segments, time stamps, and the extensions of other programs
  (heart rate, power, colours of the line)
- in a `<wpt>` that was in the file: `<link>`, `<time>`, other programs'
  extensions, and a `<cmt>` that is not GPeeks' own
- the layout of the file: indentation, line ends, the digits of numbers that
  were not changed

A waypoint name in a CDATA section, which XML reads as plain text, can be
renamed like any other. Hidden waypoints, and waypoints that Replace Track
transfers to another file, retain their original XML, including foreign fields.

## Opening

`GPXLoader.load` in `Sources/GPeeks/GPX.swift` uses Foundation's `XMLParser`. It
calls a delegate for every start tag, every run of text and every end tag, and
builds no tree. The delegate, `ParserDelegate` in the same file, keeps the
points, waypoints, names and own elements that
[the format](file-format.md#the-track-and-its-name) defines, and skips the rest
of the file.

Beside what the format defines, the loader keeps two things for the writer:

- the place of each `<wpt>` among the file's `<wpt>` elements, counted from 0,
  as the `source` of its waypoint. It is nil for a hidden waypoint kept as a
  `gpeeks:hidden` element and for one added in the app. A hidden waypoint
  written as a `<wpt>` has its place among them like the others. The writer
  needs it to find the waypoint's text again.
- the original text of each `<wpt>`, for carrying a waypoint into another file
  or for hiding it.

### The compatibility check

After XML parsing, `GPXCompatibility` checks the
[declaration](file-format.md#file-compatibility) in the original document,
before the route replaces the open one.

- A file that requires a higher reader level is not opened, and neither is one
  with an invalid or duplicate declaration.
- A file that requires a higher writer level opens read only: editing, automatic
  saves, Save As and copies for sharing are ruled out.

The writer checks the source on disk again at save time and checks an existing
destination before replacing it.

### Values the file does not give

- An attribute of the estimate that is missing from `gpeeks:settings`, or whose
  value is out of its range, is filled with what was last used in the app for
  that sport, or, before the app has a value for it, with the starting value in
  [Settings of the estimate](time-estimate.md#settings-of-the-estimate).
- A route switched to another sport starts from what was last used for that
  sport.
- A file without `profile`, which every file saved by GPeeks 1.1 or earlier is,
  takes as its profile the device last chosen in the app, at first the
  Hammerhead Karoo, and as `includehidden` the choice for hidden waypoints last
  made in the app, at first without the hidden ones.
- A name that was cut or dropped is shown whole, as
  [Original names](file-format.md#original-names) says.

Opening changes nothing in the file. The filled-in settings and a restored name
are written with the next save.

### From the file to the route

The loader then works out the distances, the stretches and the climbs
([Distance, ascent and climbs](distance-and-climbs.md)), and places each
waypoint along the track. A
[selected distance](file-format.md#a-selected-position-along-the-track) takes
precedence when it matches the waypoint coordinates; Replace Track checks it
again against the new track. [Saved surface](file-format.md#saved-surface) spans
are checked against the parsed track when the file is read, before any surface
is estimated.

## Saving

### When the file is written

- **The automatic save**, where "Save all changes to the GPX file immediately"
  is on, writes two seconds after the last change, into the file the route was
  last saved to.
- **Save and Save As** write at once.
- **The share button of Export for Device** writes a copy into a temporary
  folder.

After a save, every waypoint gets its new place among the file's `<wpt>`
elements, also in the states that undo would bring back. Without that, the next
save would patch the wrong element.

### The steps of a save

`GPXWriter.write` in `Sources/GPeeks/GPXWriter.swift` takes the waypoints,
optionally the settings, the notes on the route, the heights, a name for the
track and whether the track is to be turned round, a source file and a target
file. The source is the file on disk, the target is the same file or a copy.

The writer does not build the document: it reads the source again as text and
changes only what GPeeks owns. Unrelated metadata, foreign extensions and
unchanged numbers retain their original text.

The steps, in this order:

1. **Read the source as text**, using its declared encoding, or UTF-8 when none
   is declared. Only an `<?xml …?>` declaration at the very start of the file
   counts; one quoted in a comment further on, or an `encoding=` elsewhere, does
   not. UTF-16 is also detected from its byte-order mark or recognisable
   opening. Saving uses UTF-8 and updates the XML encoding declaration.
2. **Direction**, if the track was turned round (Reverse Track): the points are
   moved, each as a whole with its height, time and extensions, so that the last
   point of the last segment comes first. The segments stay where they are, with
   their names and extensions; each takes in as many points as its counterpart
   at the other end had, so that a gap between two segments stays between the
   same two points. For example, a segment of 3 points followed by one of 2
   becomes a first segment of 2 points and a second of 3: the first takes the
   last two points of the track, the second the other three. A point that lands
   in a `<rte>` from a `<trkseg>`, or the other way round, takes the tag of its
   new place. Times in the points are not changed and now run backwards. A point
   at no place on Earth is not moved. `GPXLoader.reversed` turns the track in
   the window the same way, so that the saved file, read again, gives the same
   distances to the last digit. A selected distance of a waypoint becomes the
   track length minus that distance. Reversing is not a step of the undo
   history; reversing again turns the track back.
3. **Heights**, if they were loaded, for a file that had none or in place of
   those it had (Replace Elevation Data): in every `<trkpt>` and `<rtept>` the
   `<ele>` is replaced where it stands; a point without one gets it as its first
   child. A point written as `<trkpt … />` gets an end tag. A point whose `lat`
   and `lon` are no place on Earth is left as it is, since the loader leaves it
   out. The number of points that take a height must equal the number of
   heights, or the save fails. These are the track points with a place on Earth,
   or the route points where the file has no track points. The heights are for
   those points in their new order.
4. **Hidden waypoints**: the `gpeeks:hidden` elements in `<metadata>` are
   removed and written again from the waypoints that are hidden now.
5. **Settings**: the same for `gpeeks:settings`, if settings were given.
6. **Notes**: the same for `gpeeks:notes`, if notes were given; without a text
   the file has no such element afterwards.
7. **The name of the track**, if it was changed (Rename) or cut since the last
   save: see [The name of the track](#the-name-of-the-track). `gpeeks:title` is
   written again with it.
8. **Surface** replaces the previous block when matches are available. Explicit
   removal deletes the block while preserving unrelated extensions. Reversing
   the track also reverses the matches and updates the checksum. Replacing
   heights preserves the matches.
9. **Compatibility** records the release and the minimum reader and writer
   levels in a single declaration.
10. **Waypoints**: all `<wpt>` elements are cut out of the text and their texts
    kept. Then one block of `<wpt>` elements is put before the first `<trk>` or
    `<rte>`, in the order of the waypoints in the app.
11. **Write** the text as UTF-8 with `.atomic`: to a temporary file that then
    takes the place of the target, so there is never half a file.

For steps 4 to 9, `<metadata>` and its `<extensions>` are made where the file
has none, and an `<extensions>` left empty is removed.

### The name of the track

The format takes the name of the route from
[several places](file-format.md#the-name-of-the-track). So
`GPXWriter.text(_:withName:)` puts the new name into every one of these that is
there: the `<name>` of each `<trk>` and `<rte>` that has one, and that of
`<metadata>`. A track without a `<name>` beside one that has it stays without.

- The `<name>` is looked for only in the part of the element where GPX puts it:
  before the first `<trkseg>`, `<rtept>` or `<extensions>`, and in `<metadata>`
  before `<author>`, who has a `<name>` of their own. The names of waypoints and
  of points are not touched.
- A name written as CDATA or as an empty element (`<name/>`) is replaced as a
  whole.
- A file that names its track nowhere gets a `<name>` with the file name without
  its extension, as the first thing in its first `<trk>` or `<rte>`.
- Saved without a change to the name, the file's names stay as they are, also
  where they differ from each other. The exception is a title that was cut. If
  the `<name>` that names the track is missing or only the beginning of
  `gpeeks:title`, it gets the [whole title](file-format.md#original-names)
  again, and so does each other `<name>` of a `<trk>`, `<rte>` or `<metadata>`
  that is only the beginning of the title.

### A waypoint that was in the file

Its old text is kept and patched (`GPXWriter.patched`). Only this is brought up
to date:

- `lat` and `lon`, where the waypoint was moved. A coordinate within 0.0000005
  degrees of the file's keeps the digits the file gave it; any other is written
  with six decimals.
- `<ele>`: replaced when the height differs from the waypoint's by 0.05 m or
  more, added when the waypoint has a height and the point has no `<ele>`, and
  removed when the waypoint has none.
- `<name>`, with the waypoint's name as the app holds it. A name that a device
  or another program has cut is restored as described in
  [Original names](file-format.md#original-names).
- `<desc>`: the note and the timing text: replaced when they differ, added when
  missing, and removed when there is neither.
- `<cmt>`, but only when it is
  [GPeeks' own text](file-format.md#the-standard-elements). Somebody else's
  comment stays.
- `<sym>` and `<type>`: removed and written again for the device the file names
  in its settings.
- `gpeeks:waypoint` in `<extensions>`: removed and written again.

What GPeeks does not know of stays in the element as it was: `<link>`, `<time>`,
other programs' extensions.

### A new waypoint

It is put together as text (`GPXWriter.element`), with the children in the order
the GPX schema wants. Texts are escaped by a function of the writer's own, as
[the format](file-format.md#value-types) says for a text.

### Where a hidden waypoint goes

Whether a hidden waypoint is written as a `<wpt>` is decided by
`FileSettings.export`, a `WaypointExport` that the file keeps as `includehidden`
in [the settings of the route](file-format.md#the-settings-of-the-route).
Without it a hidden waypoint is a `gpeeks:hidden` element in `<metadata>`, and
its original `<wpt>` text is retained in the optional Base64 `xml` attribute.
The same original is kept in memory when Replace Track carries a waypoint into
another file. With it a hidden waypoint is a `<wpt>` like the others, with
`hidden="true"` in its `gpeeks:waypoint`.

### Texts too long for the Karoo

The Karoo profile warns if a [name](hammerhead-karoo.md#names) contains a line
break or exceeds 50 characters. It estimates three lines of 25 characters each
for the entire [description](hammerhead-karoo.md#notes), including times and
spaces. Each explicit line break starts a new line. The GPX keeps the full text.

## Why the file is not written with a parser

A writer that produces the document from events or from a tree writes all of it
anew. GPeeks would have to keep everything the parser skips now and write it out
again, and the layout of the file and the form of its numbers would change with
every save. Patching the text leaves a file that differs from the one opened
only where something was changed, and GPeeks need not know what else a file can
hold.

The Python scripts of the GPeeks skill (`Contrib/Skills/gpeeks`),
`add_waypoints.py` and `set_settings.py`, patch the text in the same way.

## Limits of patching the text

- **Memory and time.** The whole file is in memory as one string, and each step
  searches it again. A pattern that can match at every line of the file takes
  seconds on a long recorded ride, so a search starts at a tag such as `<wpt` or
  in `<metadata>`. A new pattern must not begin with something that matches at
  every line, such as `[ \t]*`.
- **Elements are found by their place in the document.** `XMLText` scans the
  text as XML: it skips comments, CDATA and processing instructions, and
  respects quotes around attributes. The writer changes a waypoint only as a
  direct child of `<gpx>`, a waypoint's height, name, note, comment and device
  fields only as direct children of that `<wpt>`, a route name only as a direct
  child of `<metadata>`, `<trk>` or `<rte>`, and its own elements only as direct
  children of `<metadata><extensions>` or of a waypoint's `<extensions>`.
  Commented examples, author names and lookalikes nested in foreign extensions
  stay as they are.
- **Attributes are found by their quotes.** Coordinate-like text inside another
  value is not a coordinate.
- **Containers keep what they hold.** A self-closing `<metadata>` or
  `<extensions>` retains its attributes when it is expanded. An empty container
  is removed only if it has no comments or attributes to preserve.
- **Heights go to the points of the track alone.** Commented and foreign nested
  points enter neither the geometry nor the list of heights. A point at no place
  on Earth remains unchanged. Where a point has several direct `<ele>`, they
  become one, and the first takes the new height. A count that does not match
  fails before either source or target is written. The replacement copies slices
  of the original text in a single pass.

The remaining known compatibility limits are in [Known issues](known-issues.md).

## Code reference

**Code**

: **What it does**

`GPXLoader`, `ParserDelegate` (`GPX.swift`)

: Read the file and build the route.

`GPXWriter` (`GPXWriter.swift`)

: Patches the text of the file: `write` for a whole save, `patched` and
`element` for a waypoint, `text(_:withName:)` for the name, `sources` for the
places of the waypoints after a save.

`XMLText` (`XMLText.swift`)

: Locates elements and attributes in the text. A small `XMLParser` decodes leaf
text and entities.

`GPXCompatibility` (`GPXCompatibility.swift`)

: Reads and writes the declaration.

`ViewerModel.saveNow`, `ViewerModel.save`, `ViewerModel.noteSources`

: The automatic save, Save and Save As, and the new places of the waypoints
after a save.

`SharedGPX` (`Waypoints.swift`)

: Writes the copy for the share button of Export for Device.

File encoding, CDATA names, hidden waypoint round trips and transferred waypoint
fields are covered by `FilePreservationTests`.

## Checking a change to the writer

The binary has checks that write a file and read it back. They need no window.
Each takes a GPX file with waypoints and a track as `in.gpx`, such as a sample
from `Fixtures/` (see `Fixtures/README.md`), and writes `out.gpx`:

```sh
BIN="$(swift build -c release --show-bin-path)/GPeeks"
"$BIN" --edit-test in.gpx out.gpx        # changes the first waypoint, hides the last
"$BIN" --settings-test in.gpx out.gpx    # writes fixed settings
"$BIN" --poi-test in.gpx out.gpx         # adds one waypoint of every kind
"$BIN" --elevation-test in.gpx out.gpx   # fetches heights from terrain tiles and writes them
```

`--edit-test` prints `same waypoints read back` with the number of hidden
waypoints, or `DIFFERENT` with both lists; `--settings-test` prints
`same settings read back` or `DIFFERENT`. `--elevation-test` requests the
terrain tiles under the track ([Elevation data](elevation-data.md#where-from)).
`diff in.gpx out.gpx` shows that nothing else changed: for `--edit-test`, the
first waypoint and the last one, which is hidden; for `--settings-test`, the
settings in `<metadata>`.
