---
summary: >-
  How GPeeks reads a GPX file and saves changes back into it without touching
  what it does not own.
---

# Reading and writing the GPX file

How GPeeks reads a GPX file and how it writes one. What the elements and
attributes mean is not repeated here: that is in
[The GPeeks file format](file-format.md).

Saving updates waypoints, route settings, notes and available surface matches
while preserving the original track and unrelated data. Heights and the track
name change only when requested. Known limitations of saving are in
[Known issues](known-issues.md).

The [file compatibility check](file-format.md#file-compatibility) runs before
the route replaces the open one. A file that requires a higher writer level
opens read only: editing, automatic saves, Save As and copies for sharing are
ruled out. A file that requires a higher reader level is not opened, and neither
is one with an invalid or duplicate declaration. The writer checks the source on
disk again at save time and checks an existing destination before replacing it.

For developers, the sections below start with the save entry points, then trace
reading and writing, their trade-offs and the checks required for changes. The
reader uses an event parser; the writer patches the original file text rather
than serialising a new XML document: `XMLText` locates waypoint and metadata
elements, and a small `XMLParser` decodes leaf text and entities. Track-height
replacements use the same XML boundaries and copy original text slices in a
single pass. The resulting text is written atomically, as step 11 describes.

## Who calls the writer

- `ViewerModel.saveNow`: the automatic save, where "Save all changes to the GPX
  file immediately" is on: two seconds after the last change, into the file it
  was last saved to.
- `ViewerModel.save`: Save and Save As.
- `SharedGPX`: the share button of Export for Device writes a copy into a
  temporary folder.
- The checks below.

After a save, `ViewerModel.noteSources` gives every waypoint its new place among
the file's `<wpt>` elements (`GPXWriter.sources`), also in the states that undo
would bring back. Without that, the next save would patch the wrong element.

## Reading

`GPXLoader.load` in `Sources/GPeeks/GPX.swift` uses Foundation's `XMLParser`. It
calls a delegate for every start tag, every run of text and every end tag, and
builds no tree. The delegate, `ParserDelegate` in the same file, keeps only what
GPeeks uses:

**Element**

: **What is kept**

`<trkseg>`, `<rte>`

: a new segment; a `<rte>` only in a file without track points (below)

`<trkpt>`, `<rtept>`

: `lat`, `lon` and `<ele>`

`<wpt>`

: `lat`, `lon`, `<ele>`, `<name>`, `<cmt>`, `<desc>`, `<sym>`, `<type>`, and its
place among the file's `<wpt>` elements, counted from 0

`gpeeks:waypoint` in a `<wpt>`

: all its attributes

`gpeeks:settings` in `<metadata>`

: all its attributes, which become the settings of the route (`FileSettings`)

`gpeeks:hidden` in `<metadata>`

: a waypoint that is no `<wpt>`

`gpeeks:notes` in `<metadata>`

: its text, the notes on the route; of several the first

`gpeeks:title` in `<metadata>`

: its text, the whole title of the route; of several the first

`gpeeks:surface` in `<metadata>`

: [Saved surface](file-format.md#saved-surface) spans are checked against the
parsed track when the file is read, before any surface is estimated.

`<name>` of `<trk>`, `<rte>` or `<metadata>`

: the name of the track

A `<rte>` in a file that also has track points is left out: it is the plan the
track was made from, the points a device is to route through, and the track is
the way it found (TomTom MyDrive writes both). Read, reversed or given heights,
the file's track is its track points then; the route stays as it is. A file of
routes alone is its routes.

Track points belong directly to `<gpx><trk><trkseg>`, route points directly to
`<gpx><rte>`, and waypoints directly to `<gpx>`. Their recognised fields must be
direct children too. Points, and fields with the names GPeeks reads, nested in
foreign extensions do not change the route, the `source` of its waypoints or its
height list.

Everything else in the file is skipped: time stamps, links, other programs'
extensions. GPeeks' own elements are recognised by their qualified name, their
actual namespace declaration on the element, and their direct parent in the GPX
structure. The prefix need not be `gpeeks`. A namespace mentioned in an
unrelated attribute or an element nested within foreign data does not claim
ownership.

After XML parsing, `GPXCompatibility` checks the declaration in the original
document. `GPXLoader` records whether the file is read-only in this release: its
minimum writer level is above the writer level of this release (see
[File compatibility](file-format.md#file-compatibility)). It then works out the
distances, the stretches and the climbs, and places each waypoint along the
track. A [selected distance](file-format.md#a-selected-position-along-the-track)
takes precedence when it matches the waypoint coordinates. A waypoint's `source`
is the place of its `<wpt>` in the file; it is nil for a hidden waypoint kept as
a `gpeeks:hidden` element and for one added in the app. A hidden waypoint
written as a `<wpt>` has its place among them like the others. The writer needs
it to find the waypoint's text again.

## Writing

`GPXWriter.write` in `Sources/GPeeks/GPXWriter.swift` takes the waypoints,
optionally the settings, the notes on the route, the heights, a name for the
track and whether the track is to be turned round, a source file and a target
file. The source is the file on disk, the target is the same file or a copy.

GPeeks keeps the parsed route and plan, plus the original waypoint XML for
carrying a waypoint into another file or for hiding it. So the writer does not
build the document: it reads the source again as text and changes only what
GPeeks owns. Unrelated metadata, foreign extensions and unchanged numbers retain
their original text. Of the track only three things are ever changed, and only
when asked for: its direction, the heights and the name.

The steps, in this order:

1. **Read the source as text**, using its declared encoding, or UTF-8 when none
   is declared. Only an `<?xml …?>` declaration at the very start of the file
   counts; one quoted in a comment further on, or an `encoding=` elsewhere, does
   not. UTF-16 is also detected from its byte-order mark or recognisable
   opening. Saving uses UTF-8 and updates the XML encoding declaration.
2. **Direction**, if the track was turned round (Edit > Reverse Track): the
   points are moved, each as a whole with its height, time and extensions, so
   that the last point of the last segment comes first. The segments stay where
   they are, with their names and extensions; each takes in as many points as
   its counterpart at the other end had, so that a gap between two segments
   stays between the same two points. For example, a segment of 3 points
   followed by one of 2 becomes a first segment of 2 points and a second of 3:
   the first takes the last two points of the track, the second the other three.
   A point that lands in a `<rte>` from a `<trkseg>`, or the other way round,
   takes the tag of its new place. Times in the points are not changed and now
   run backwards. A point at no place on Earth is not moved.
   `GPXLoader.reversed` turns the track in the window the same way, so that the
   saved file, read again, gives the same distances to the last digit. Reversing
   is not a step of the undo history; reversing again turns the track back.
3. **Heights**, if they were loaded, for a file that had none or in place of
   those it had (Edit > Replace Elevation Data…): in every `<trkpt>` and
   `<rtept>` the `<ele>` is replaced where it stands; a point without one gets
   it as its first child. A point written as `<trkpt … />` gets an end tag. A
   point whose `lat` and `lon` are no place on Earth is left as it is, since the
   loader leaves it out. The number of points that take a height must equal the
   number of heights, or the save fails. These are the track points with a place
   on Earth, or the route points where the file has no track points. The heights
   are for those points in their new order.
4. **Hidden waypoints**: the `gpeeks:hidden` elements in `<metadata>` are
   removed and written again from the waypoints that are hidden now.
5. **Settings**: the same for `gpeeks:settings`, if settings were given.
6. **Notes**: the same for `gpeeks:notes`, if notes were given; without a text
   the file has no such element afterwards.
7. **The name of the track**, if it was changed (File > Rename…, or a double
   click on the name in the toolbar) or cut since the last save: see below.
   `gpeeks:title` is written again with it.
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

The loader takes the name from the `<name>` of a `<trk>` or `<rte>`, the last
one if there are several, else from the `<name>` of `<metadata>`, else from the
name of the file. So `GPXWriter.text(_:withName:)` puts the new name into every
one of these that is there: the `<name>` of each `<trk>` and `<rte>` that has
one, and that of `<metadata>`. A track without a `<name>` beside one that has it
stays without.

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
- `<cmt>`, but only when every part of it starts with "Cut-off" or "Stop", the
  text GPeeks writes there. Somebody else's comment stays.
- `<sym>` and `<type>`: removed and written again for the device the file names
  in its settings.
- `gpeeks:waypoint` in `<extensions>`: removed and written again.

What GPeeks does not know of stays in the element as it was: `<link>`, `<time>`,
other programs' extensions.

### A new waypoint

It is put together as text (`GPXWriter.element`), with the children in the order
the GPX schema wants. `&`, `<` and `>` are escaped by a function of the writer's
own; in attributes also `"`, and in the attributes of `gpeeks:hidden` line
breaks and tabs. The notes on the route are the content of their element, where
a line break stays one; only a carriage return is written as `&#13;`.

### Where a hidden waypoint goes

Whether a hidden waypoint is written as a `<wpt>` is decided by
`FileSettings.export`, a `WaypointExport` that the file keeps as `includehidden`
in [the settings of the route](file-format.md#the-settings-of-the-route).
Without it a hidden waypoint is a `gpeeks:hidden` element in `<metadata>`, and
its original `<wpt>` text is retained in the optional Base64 `xml` attribute.
The same original is kept in memory when Replace Track carries a waypoint into
another file. With it a hidden waypoint is a `<wpt>` like the others, with
`hidden="true"` in its `gpeeks:waypoint`.

## Why the file is not written with a parser

A writer that produces the document from events or from a tree writes all of it
anew. GPeeks would have to keep everything the parser skips now and write it out
again, and the layout of the file and the form of its numbers would change with
every save. Patching the text leaves a file that differs from the one opened
only where something was changed, and GPeeks need not know what else a file can
hold.

The Python scripts of the GPeeks skill (`Contrib/Skills/gpeeks`),
`add_waypoints.py` and `set_settings.py`, patch the text in the same way.

## What this costs

- **The whole file is in memory as one string**, and each step searches it
  again. A pattern that can match at every line of the file takes seconds on a
  long recorded ride, so a search starts at a tag such as `<wpt` or in
  `<metadata>`. A new pattern must not begin with something that matches at
  every line, such as `[ \t]*`.
- **Waypoint boundaries are scanned as XML text.** `XMLText` skips comments,
  CDATA and processing instructions, and respects quotes around attributes. Only
  direct children of `<gpx>` are replaced. Renaming changes the waypoint's own
  `<name>`, not a name inside another program's extension. The original source
  text is retained instead of serialising a new XML document.
- Waypoint height, name, note, comment and device fields are located as direct
  children. Their counterparts in foreign extensions and comments are preserved.
  Attribute edits use quoted attribute boundaries; coordinate-like text inside
  another value is not a coordinate. Own extension elements are identified by
  their namespace declaration, and self-closing extensions are reused.
- Metadata and its direct extensions are scanned as real containers too.
  Commented examples and nested foreign lookalikes are preserved; self-closing
  containers retain their attributes when expanded. Empty containers are removed
  only if they have no comments or attributes to preserve.
- Route names are direct children of actual metadata, track or route elements.
  Commented examples, author names and foreign nested tracks are preserved;
  reading uses the same direct-parent rule. CDATA contents and quoted tag
  attributes do not affect the element boundaries.
- Track-height edits use actual track/route points and their direct height
  fields. Commented and foreign nested points do not enter the geometry or the
  height list; quoted coordinate examples are not coordinates. Invalid points
  remain unchanged, duplicate direct heights become one (the first takes the new
  height), and a count mismatch fails before either source or target is written.

File encoding, CDATA names, hidden waypoint round trips and transferred waypoint
fields are covered by `FilePreservationTests`. The remaining known compatibility
limits are in [Known issues](known-issues.md).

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
