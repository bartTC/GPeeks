# Fixtures

GPX and FIT files for manual checks and automated tests. The routes are made up. Most end at
the Alter Markt in Stralsund. `Tests/GPeeksTests/FixtureFilesTests.swift` opens each GPX file
and checks it against `Tests/GPXFixtures.json`.

Run `just gpx list` to list the fixtures and `just gpx open overlapping` to open a temporary
copy of `waypoints/overlapping.gpx`. Autosave writes to the copy.

## Device tests

Edit `devices/GPeeks Compatibility Test.gpx` and run `just gpx generate` to rebuild the FIT download. `garmin_fit.py` reads the saved GPX plan. The generator leaves the GPX untouched. For another timed cycling plan, run `just gpx fit route.gpx route.fit`.

The converter needs a planned start and a single track segment with increasing timestamps. Track times give the reference pace. A break is a separate timer. Selected visits must match a track record. The converter uses the start to turn each absolute deadline into a duration.

| File | What it is | What to look at |
| --- | --- | --- |
| `devices/GPeeks Compatibility Test.fit` | A 15 km route with 17 symbol checks, three offsets and two visits to one location. | OUT at 12.30 km with a 3 min break, BACK at 14.70 km with a 60 min cut-off and a 75 min finish cut-off. |
| `devices/GPeeks Compatibility Test.gpx` | A 15 km route with 17 symbol checks, three offsets and two visits to one location. | Compare the three offsets at km 10. GPeeks keeps OUT and BACK on separate visits. |

## Saved surface data

Compare the three sports offline. Invalid matches leave the track intact.

| File | What it is | What to look at |
| --- | --- | --- |
| `surface/cycling.gpx` | Three points and six different surfaces on a flat track. | Check the stop halfway and the slower gravel and dirt stretches without regional data. |
| `surface/hiking.gpx` | Three points and six different surfaces on a flat track. | Check the stop halfway and the slower gravel and dirt stretches without regional data. |
| `surface/running.gpx` | Three points and six different surfaces on a flat track. | Check the stop halfway and the slower gravel and dirt stretches without regional data. |
| `surface/short.gpx` | A 50 m path without heights. | One gravel stretch, no estimate. |
| `surface/segments.gpx` | Two 100 m segments separated by a gap. | The second starts on dirt. |
| `surface/gap.gpx` | Unusable surface data (gap). | Read the entire route without using any saved surface. |
| `surface/overlap.gpx` | Unusable surface data (overlap). | Read the entire route without using any saved surface. |
| `surface/incomplete.gpx` | Unusable surface data (incomplete). | Read the entire route without using any saved surface. |
| `surface/invalid-number.gpx` | Unusable surface data (invalid-number). | Read the entire route without using any saved surface. |
| `surface/missing.gpx` | Unusable surface data (missing). | Read the entire route without using any saved surface. |
| `surface/other-kind.gpx` | Unusable surface data (other-kind). | Read the entire route without using any saved surface. |
| `surface/duplicate.gpx` | Unusable surface data (duplicate). | Read the entire route without using any saved surface. |
| `surface/foreign.gpx` | Unusable surface data (foreign). | Read the entire route without using any saved surface. |
| `surface/stale.gpx` | Unusable surface data (stale). | Read the entire route without using any saved surface. |
| `surface/nested.gpx` | Unusable surface data (nested). | Read the entire route without using any saved surface. |
| `surface/mountains-cycling.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Check 97 surface spans and compare the five cut-off margins with the plain course. |
| `surface/mountains-cycling-plain.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Same course and plan without saved surface matches. |
| `surface/mountains-hiking.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Check 97 surface spans and compare the five cut-off margins with the plain course. |
| `surface/mountains-hiking-plain.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Same course and plan without saved surface matches. |
| `surface/mountains-running.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Check 97 surface spans and compare the five cut-off margins with the plain course. |
| `surface/mountains-running-plain.gpx` | 200 km with 4,320 m of climbing, five stops and an evening start. | Same course and plan without saved surface matches. |

## GPeeks format compatibility

The minimum reader and writer levels are independent of the app release.

| File | What it is | What to look at |
| --- | --- | --- |
| `compatibility/compatible.gpx` | A later writer with minReader="1" minWriter="1". | Open and edit despite the newer writer. |
| `compatibility/read-only.gpx` | A later writer with minReader="1" minWriter="3". | Open in Companion and read-only on the Mac. Both scripts refuse edits. |
| `compatibility/future.gpx` | A later writer with minReader="3" minWriter="3". | Ask for an update. Keep the current ride and original file. |
| `compatibility/invalid.gpx` | A later writer with minReader="1.5" minWriter="2". | Report invalid requirements separately from a future format. |
| `compatibility/foreign.gpx` | A later writer with minReader="9" minWriter="9". | Ignore the foreign namespace and keep the extension on save. |

## Tracks

What the track itself can be like.

| File | What it is | What to look at |
| --- | --- | --- |
| `tracks/line-10km.gpx` | 10 km due north: 2 km flat, 5 km up at 8 %, 3 km down at 5 %. | The plain case: one climb, one descent, every number easy to check. |
| `tracks/no-elevation.gpx` | The same 10 km without any &lt;ele&gt;. | No profile, no climbs, no time estimate; the offer to fetch heights. |
| `tracks/partial-elevation.gpx` | The same 10 km; every third point has no &lt;ele&gt;. | The profile has no gaps or spikes where heights are missing. |
| `tracks/flat-20km.gpx` | 20 km at 5 m above the sea, without a single metre of climbing. | No climbs, an empty list of climbs, a profile that is a line. |
| `tracks/noisy-flat-20km.gpx` | 20 km flat, with heights that jump by up to 2 m as a GPS records them. | The ascent stays near 0 m: the noise is not counted as climbing. |
| `tracks/steep.gpx` | 6 km: 1 km up at 25 %, 1 km flat, 1 km down at 25 %, 1 km up at 15 %, 1 km up at 30 %, 1 km flat. | Colours beyond the end of the palette (20+ %), speed on very steep ground both ways. |
| `tracks/mountains-120km.gpx` | 120 km of rolling mountains: long climbs with short ones on them. | Many climbs and descents of different size; labels on the map and numbers in the profile that crowd. |
| `tracks/same-climb-twice.gpx` | 5 km up at 7 %, back down the same road, and up it again. | One label on the map for both times up, both in the list; a waypoint on the road has one place. |
| `tracks/two-segments.gpx` | One track in two &lt;trkseg&gt;, with 2 km missing between them. | No line across the gap; distance does not count it. The heights jump by 160 m at the gap. |
| `tracks/two-segments-apart.gpx` | One track in two &lt;trkseg&gt;, the second 3 km east of where the first ends. | Plain, coloured by gradient or by surface: only a dashed curve across the gap, leaving and arriving northwards. |
| `tracks/track-and-route.gpx` | A &lt;rte&gt; of 3 points it was planned from, then the &lt;trk&gt; of the 10 km line, as TomTom MyDrive writes it. | Only the track: 10 km, no straight lines between the 3 points of the route, no dashed curve. |
| `tracks/two-tracks.gpx` | Two &lt;trk&gt; in one file: 4 km, and 4 km further north and east. | Both are shown as one route, one after the other. |
| `tracks/route.gpx` | A &lt;rte&gt; with &lt;rtept&gt; instead of a track, a point every kilometre. | A route is read like a track. |
| `tracks/one-point.gpx` | A track of a single point. | Opens without a crash; there is nothing to show. |
| `tracks/two-points.gpx` | Two points 15 km apart, as a route planner writes a straight line. | A 15 km line; no heights between its ends. |
| `tracks/standing-still.gpx` | 50 points at the same place: a recording that never moved. | A track of 0 km: nothing divides by its length. |
| `tracks/antimeridian.gpx` | 20 km eastwards across 180° of longitude, on Taveuni in Fiji. | The map shows the track in one piece, not a line around the world. |
| `tracks/southern-hemisphere.gpx` | 30 km in New Zealand, far from the time zone of the Mac, with a start time. | Times of day in the zone of the track; the night where it is night there. |
| `tracks/long-600km.gpx` | 600 km with 6000 points and steady rolling hills. | Speed: opening, zooming and scrolling stay smooth; kilometre marks at every zoom. |
| `tracks/recorded-ride.gpx` | A ride as a bike computer records it: a time, heart rate and temperature at every point. | What GPeeks does not read is left alone, and is still there after saving. |

## Time estimates on foot

Compare hiking and running on the same profiles. Distances are approximate.

| File | What it is | What to look at |
| --- | --- | --- |
| `timing/hiking-grades.gpx` | Flat, then slopes near -5%, -10%, +20%, +5% and -20%. Flat speed and maximum ascent are omitted. | With the initial settings, the first descent is fastest. The 200 m ascent takes 40 minutes hiking or 20 running. |
| `timing/hiking-positive-offset.gpx` | The same gradients with a speed correction of +0.5 km/h. | The correction applies after the ascent limit. The steep climb is faster than the limit alone would allow. |
| `timing/hiking-negative-offset.gpx` | The same gradients with a speed correction of -1.5 km/h. | The steep climb reaches the minimum speed of 0.9 km/h. The flat leg stays above it. |
| `timing/hiking-fatigue.gpx` | Ten flat kilometres, a 1,000 m climb and a flat finish. Fatigue is 40% per moving hour. | Both the ascent rate and flat speed stay at 60% throughout the last two legs. The stop at km 5 adds no fatigue. |
| `timing/hiking-midnight.gpx` | Three flat kilometres starting at 23:40, with regular pauses, two stops and cut-offs in two time zones. | The second checkpoint closes 30 minutes after the start. Only the first stop counts there. Both count at the finish. |
| `timing/running-grades.gpx` | Flat, then slopes near -5%, -10%, +20%, +5% and -20%. Flat speed and maximum ascent are omitted. | With the initial settings, the first descent is fastest. The 200 m ascent takes 40 minutes hiking or 20 running. |
| `timing/running-positive-offset.gpx` | The same gradients with a speed correction of +0.5 km/h. | The correction applies after the ascent limit. The steep climb is faster than the limit alone would allow. |
| `timing/running-negative-offset.gpx` | The same gradients with a speed correction of -1.5 km/h. | The steep climb reaches the minimum speed of 0.9 km/h. The flat leg stays above it. |
| `timing/running-fatigue.gpx` | Ten flat kilometres, a 1,000 m climb and a flat finish. Fatigue is 40% per moving hour. | Both the ascent rate and flat speed stay at 60% throughout the last two legs. The stop at km 5 adds no fatigue. |
| `timing/running-midnight.gpx` | Three flat kilometres starting at 23:40, with regular pauses, two stops and cut-offs in two time zones. | The second checkpoint closes 30 minutes after the start. Only the first stop counts there. Both count at the finish. |

## Waypoints

What waypoints can be like, on the 10 km line unless it says otherwise.

| File | What it is | What to look at |
| --- | --- | --- |
| `waypoints/all-kinds.gpx` | One waypoint of every kind, as GPeeks writes them, 700 m apart. | Every symbol and colour, on the map, in the profile and in the list. |
| `waypoints/from-other-programs.gpx` | Waypoints as other programs write them: their own words in &lt;sym&gt; and &lt;type&gt;, links, times, extensions. | The kind GPeeks guesses for each; after an edit and a save, links, times and extensions are still in the file. |
| `waypoints/overlapping.gpx` | Waypoints on top of each other: five at one spot, three within 20 m, two pairs side by side. | Every marker can be seen and clicked; the mouse is on the one in front; markers step up, at most two steps. |
| `waypoints/crowded.gpx` | 80 waypoints on 10 km: 60 of them within 3 km, as in a town. | Markers and their pills at every zoom; the symbols above the profile; the list scrolls. |
| `waypoints/many-500.gpx` | 500 waypoints along 100 km. | Speed with many markers: opening, zooming, hovering in the list, editing one. |
| `waypoints/off-track.gpx` | Waypoints 50 m, 200 m, 400 m, 900 m, 2 km and 50 km away from the track. | Which of them have a place along the track, for each choice of the setting (100 to 1000 m); the rest come last. |
| `waypoints/cutoffs-and-stops.gpx` | 200 km with a start time: checkpoints whose cut-off is easy, tight and missed, a meal and a night's sleep. | The reserve at each checkpoint and its colour; stops shift every later time; the night in profile and stages. |
| `waypoints/evening-ride.gpx` | 140 km from 17:00 into the night with no planned stops: checkpoints whose cut-off is easy, tight and missed, water, and a finish after nightfall. No pause per hour, so the plan is the moving time. | In the simulator, check the cut-off margins, sunset, nightfall and the clock against the plan. The overview shows five surfaces with a gap from km 83 to 84. |
| `waypoints/stages.gpx` | 100 km with waypoints that end a stage by their kind, and some set by hand the other way. | The table of stages: water set to end a stage does, a checkpoint set not to does not. |
| `waypoints/finish-cutoff.gpx` | The 100 km of stages.gpx with a cut-off at the finish: it closes at 16:00, ten hours after the start at 6:00. | The finish's cut-off: 16:00 in the finish's row of the list of waypoints and in its editor, with the 10:00 h since the start, and on the finish's label on the map; the reserve, about half an hour and tight, at the right end of the profile and in the last row of the table of stages. Moving the start to another day moves it by as many days; another time on the same day not at all. |
| `waypoints/cutoffs-that-cannot-be.gpx` | 10 km with a start at 6:00 and cut-offs that cannot be: one before the start, one after the finish closes at 8:30, one earlier than the one before it. | Each is left as it is and said: in the waypoint's editor, in the finish's row (the finish closes before CP2's cut-off), and with a warning sign beside the buffer in the table of stages. |
| `waypoints/cutoffs-plausible.gpx` | 10 km with a start at 6:00, checkpoints closing at 7:00, 8:00 and 9:00 and a finish closing the next day at 6:00. | Nothing to warn of: every cut-off with its reserve, no warning in the list of waypoints, the editors or the table of stages. |
| `waypoints/cutoffs-without-start.gpx` | The cut-offs of cutoffs-plausible.gpx, and no start. | The cut-offs as times of day, with no reserve and no warning: without a start nothing is before it. |
| `waypoints/finish-before-start.gpx` | 10 km with a start on 23 July at 6:00 and a finish that closes the day before at 16:00. | The finish's cut-off is left as it is, with a warning in the finish's row of the list of waypoints and in the last row of the table of stages: before the start. |
| `waypoints/cutoffs-last-year.gpx` | The checkpoints and finish of cutoffs-plausible.gpx a year early, as from last year's file, with this year's start. | Every cut-off is before the start and said so, and none is changed. |
| `waypoints/cutoffs-mixed-offsets.gpx` | The times of cutoffs-plausible.gpx written with other offsets: the start in UTC, the checkpoints at +02:00, -04:00 and UTC, the finish in UTC. | The same as cutoffs-plausible.gpx: times are compared as moments, whatever offset they were written with. |
| `waypoints/cutoffs-unreadable.gpx` | Cut-offs as an agent or a person may write them: 'tomorrow morning' at CP1, a time without an offset at CP2, a good one at CP3, 'Sat noon' at the finish. | The file opens; a cut-off that cannot be read counts as none and is said, in the rows of the list of waypoints, in the editor and in the table of stages, with the text the file has. Saving leaves them out. |
| `waypoints/hidden.gpx` | Three waypoints to see and three hidden ones, which are kept in &lt;metadata&gt;. | Hidden ones are greyed in the list and not on the map; showing one makes it a &lt;wpt&gt; again. |
| `waypoints/side-panel.gpx` | 15 km up at 7 %, down and up again, with a start time, and a waypoint of every kind the list shows. | The side list in each of its states: climb 2 is the same as climb 1 (Cat. 2), a descent, and waypoints with a stop and a note, a cut-off met and one missed, one off the track, one of kind other with its own symbol and one without, one hidden. |
| `waypoints/names.gpx` | Names that are empty, long, in other scripts, with emoji, with signs that mean something to XML and to regular expressions. | Pills and rows do not break the layout; each name is the same after a save. |
| `waypoints/cut-names.gpx` | A route title and waypoint names that a device or another program has cut, dropped or changed, each beside the original. | The title is “Harbour &amp; Hills · 2027 edition”. A cut or missing name shows the original, a changed one stays changed. |
| `waypoints/karoo-descriptions.gpx` | A waypoint can carry the rider's note and a separate description for the device. | The first two notes come from the extension, even if the device text differs. The third note stays empty. The fourth comes from the GPX description. The last note only exists in the extension. |
| `waypoints/at-the-ends.gpx` | A waypoint exactly at the start, one exactly at the finish, and both again 30 m beside them. | Markers and the Start/Finish flags do not cover each other; times at km 0 and at the end. |
| `waypoints/finish-at-the-top.gpx` | 10 km up at 5 % from 100 m to a finish at 600 m, the highest point, with a hotel there and a finish closing at 12:00. | In the profile the hotel's symbol stands at the top right, where the finish's cut-off is: the cut-off stands a row higher, with its line going on up to it, and the symbol does not lie on it. |
| `waypoints/route-notes.gpx` | 10 km with a start time, a well and a checkpoint, and notes on the route as a whole: four lines and an empty one, with signs of XML and of Markdown. | The notes on the tab Route of the side panel, below what the estimate assumes; in the route plan below the figures, line by line; in the window of what the device shows, their row says that no device shows them. |
| `waypoints/markdown-notes.gpx` | 10 km with Markdown in the route notes and four waypoint notes, including an unfinished draft. | Compare the preview on the Mac with Companion. Check the route links and packing list, the plain text preview “Refill · Map” at the well and the ticket prices at the ferry. Check the literal code at the landing and the unfinished draft at the café. Only Companion loads the route image, after a tap. |
| `waypoints/odd-values.gpx` | Waypoints whose own values make no sense: an unknown kind, a negative stop, a cut-off that is no date, no name. | Each is read as far as it makes sense; nothing crashes. |
| `waypoints/return-pass.gpx` | A food stop on the return along the same road. | Water at 1.112 km, the turn at 2.224 km and food at 3.336 km. The hidden stop is at 3 km. |

## How the file is written

The same route, a 10 km line with two waypoints, written in different ways.

| File | What it is | What to look at |
| --- | --- | --- |
| `files/start-unreadable.gpx` | Settings whose start is 'next Saturday at 6 am', with day and night on and a finish closing at 16:00. | No start, no day and night, the finish's cut-off as a time of day; in the start's row of the list of waypoints a warning with the text the file has. |
| `files/daynight-without-start.gpx` | Settings with day and night on and no start. | Day and night are off, as they need a start; nothing to warn of. |
| `files/latin1.gpx` | Written in ISO-8859-1, as its declaration says, with umlauts in the names. | The names remain correct after saving as UTF-8. |
| `files/utf8-bom.gpx` | UTF-8 with a byte order mark before the declaration. | Opens and saves like any other. |
| `files/utf16.gpx` | Written in UTF-16. | Opens and saves as UTF-8 with the names intact. |
| `files/crlf.gpx` | Windows line ends. | After a save the line ends are as they were, also around the waypoints. |
| `files/no-declaration.gpx` | No &lt;?xml …?&gt; line at the start. | Opens and saves. |
| `files/misleading-declaration.gpx` | No &lt;?xml …?&gt; line, but a comment at the start that names another encoding and quotes a declaration. | Read as UTF-8: the names remain correct after saving, and the comment stays as it was. |
| `files/one-line.gpx` | The whole file on one line, as some devices write it. | Saving puts waypoints in without breaking it. |
| `files/gpx-1.0.gpx` | GPX 1.0, the older format. | Read like 1.1. |
| `files/prefixed-namespace.gpx` | Every element carries a prefix (&lt;gpx:trkpt&gt;), which XML allows. | Is read like a file without prefixes. |
| `files/cdata.gpx` | Names in &lt;![CDATA[ … ]]&gt;. | The names read right and can be renamed, including angle brackets and ampersands. |
| `files/comments.gpx` | XML comments between and inside the elements, one of them with a &lt;wpt&gt; in it. | What is commented out is no waypoint, and stays a comment after a save. |
| `files/xml-waypoint-boundaries.gpx` | Commented waypoint examples, a quoted greater-than sign and a foreign name. | The comment and foreign name survive saving; the two real waypoints can be renamed and hidden without losing their attributes. |
| `files/xml-waypoint-fields.gpx` | Quoted coordinate-like text, commented fields and foreign waypoint fields. | Move and rename a waypoint, change its note and save. Only its direct fields change; the comment, foreign fields and custom attribute survive. |
| `files/xml-metadata-boundaries.gpx` | Commented metadata examples and foreign settings-like extensions. | Change the speed settings and hide a waypoint, then save. Real settings and hidden waypoints are stored in the real metadata; comments, foreign data and custom attributes survive. |
| `files/xml-route-names.gpx` | CDATA route names, commented examples and a nested foreign track name. | Rename the route and save. Only actual metadata and track names change; the comment and nested foreign name remain intact. |
| `files/xml-height-boundaries.gpx` | Commented points, quoted attributes and foreign height/point data. | Replace elevation data and save. Only actual points and their direct heights change; comments, custom attributes and nested foreign data survive. |
| `files/settings.gpx` | The settings GPeeks keeps in a file: start, day and night, the sport (cycling), rider and bike. | The panel shows them; another file opened after it does not take them over. |
| `files/settings-hiking.gpx` | The settings of a route on foot: the sport is hiking, with a speed on the flat in place of rider and bike. | The tab Route of the side panel shows hiking and its five numbers; the times are walking times, about 2:40 h for the 10 km. |
| `files/settings-running.gpx` | A run with a flat pace of 5 minutes per kilometre and a limit of 500 metres of ascent per hour. | The route shows running, 5:00 min/km on the flat and 500 m/h uphill. The climb takes at least 48 minutes before pauses. |
| `files/settings-odd.gpx` | Settings that cannot be: no power, a bike that does not exist, a start that is no date. | Each falls back to its default; day and night are off without a start. |
| `files/waypoints-after-track.gpx` | The &lt;wpt&gt; elements stand after the track, where GPX does not want them but some programs put them. | They are read; a save moves them before the track. |

## Replace Track

One file to open and others whose route takes the place of its own: what becomes of the waypoints and the settings.

| File | What it is | What to look at |
| --- | --- | --- |
| `replace/planned.gpx` | The 10 km line as GPeeks wrote it: a checkpoint with a cut-off at km 7, a meal of 45 minutes at km 4, water at km 2 with a height of its own, a hidden hotel at km 9, and settings. | Open this one, then File &gt; Replace Track… with one of the others. |
| `replace/moved-30m.gpx` | The same line drawn 30 m further east, as after a change in a route planner, without waypoints. | All four waypoints of planned.gpx are there, with cut-off, stop and settings; the hotel is still hidden. |
| `replace/shortened-5km.gpx` | Only the first 5 km of the line. | The checkpoint at km 7 and the hotel at km 9 stay in the list without a kilometre; a message says that two waypoints are far from the route. |
| `replace/no-elevation.gpx` | The line without any &lt;ele&gt;. | The water keeps its height of 100 m; no profile until heights are loaded. |
| `replace/with-waypoints.gpx` | The line with waypoints of its own, by another program: the water of planned.gpx again 20 m away, a shop at km 5, a summit at km 7. | The water is there once, as planned.gpx had it; shop and summit are added; the summit and CP1 are two waypoints at one place. |
| `replace/other-gpeeks-file.gpx` | The line as another file of GPeeks: a checkpoint at km 1 with a cut-off, a hotel at km 8 with a stop of 6 hours, and settings with another start and 210 W. | Its waypoints come with cut-off and stop; start time and power stay those of planned.gpx. |

## Replay

A planned route and a recorded ride to open together in the [Companion replay](https://gpeeks.app/docs/companion-replay/). The tests open only the route.

| File | What it is | What to look at |
| --- | --- | --- |
| `replay/skipped-blocks.gpx` | A straight road of 8 km with detours around three square blocks of 50, 150 and 400 m. Each has a food stop of 10 minutes in the middle of its far side. | 9.2 km with stops at 1.575, 3.825 and 6.5 km. Replay it with skipped-blocks.fit. |
| `replay/skipped-blocks.fit` | The ride for skipped-blocks.gpx: straight on at 25.2 km/h past all three detours, a position every second for 19 minutes. | The 50 m block counts as reached, as the ride comes within 100 m of its stop. At 150 m Companion stays on track and at 400 m it reports off track. After each block the next waypoint is the target, and the finish no longer includes the missed stop. |

## Broken files

Files that cannot be opened, or that have something impossible in them.

| File | What it is | What to look at |
| --- | --- | --- |
| `broken/empty.gpx` | A file of 0 bytes. | A message that the file could not be read. |
| `broken/not-xml.gpx` | Plain text, not XML. | A message that the file could not be read. |
| `broken/html.gpx` | A web page saved under the name of a GPX file, as a failed download leaves it. | A message, no crash. |
| `broken/json.gpx` | JSON in place of XML. | A message that the file could not be read. |
| `broken/binary.gpx` | Bytes that are no text at all (the start of a PNG picture). | A message that the file could not be read. |
| `broken/truncated.gpx` | A good file cut off in the middle of the track, as an interrupted download leaves it. | A message that the file could not be read; not half a track. |
| `broken/mismatched-tags.gpx` | An element that is closed by another name. | A message that the file could not be read. |
| `broken/no-points.gpx` | Well-formed GPX with nothing in it but its name. | The message that the file has no track or route points. |
| `broken/waypoints-only.gpx` | Waypoints and no track: valid GPX, but nothing for GPeeks to show. | The message that the file has no track or route points. |
| `broken/empty-track.gpx` | A track with a segment and no point in it. | The message that the file has no track or route points. |
| `broken/points-without-place.gpx` | Track points without lat and lon, or with words in them. | The message that the file has no track or route points. |
| `broken/some-points-without-place.gpx` | A good track of 101 points in which two have no place: one lacks lat and lon, one lacks lon. | Opens with the 99 points that have a place. |
| `broken/impossible-places.gpx` | Latitudes beyond 90° and longitudes beyond 180° among 40 good points, and a waypoint at 123° north. | No crash on the map; the impossible points and the waypoint are left out. |
| `broken/not-a-number.gpx` | Heights and places that say NaN and inf, which a faulty export can write, among 38 good points. | No crash; such a height is no height, such a point is left out. |
| `broken/huge-numbers.gpx` | Heights of a million metres, far below the sea floor and 1e300 among good ones. | No crash; the profile is whatever it is. |

## A large file

`just gpx large` writes `large/monster.gpx`, a route far longer than anyone plans in one piece:
3,262 km and 130,498 points from Geraardsbergen to Istanbul, starting with 15 laps of the same 20 km
loop with one climb, then hills and high mountains, with 228 waypoints after the laps. It is for
trying by hand how GPeeks copes with a large file (`just gpx open monster` opens it). It is not in
git, it is the same every time, and neither the tests nor `just mac smoke` open it; `large.py` makes it.

## Route plans

`route-plans/` has the route plan of some of the files above as Markdown, as GPeeks is to write it:
`cutoffs-and-stops.md`, `hidden.md`, `names.md` and `route-notes.md` for the files of these names in
`waypoints/`.
They are written by hand, not by `make.py`: `RoutePlanTests` compares each with what GPeeks makes of
its file, with numbers and days as in Britain and the words in English.
