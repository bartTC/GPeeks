# Known issues

What GPeeks is known to get wrong or to leave out, as of 8 December 2026. An issue is taken off this list when it is fixed.

**Check file compatibility before saving a plan through another tool.** Hiding waypoints can lose their extra data; other programs may discard hidden waypoints altogether. Non-UTF-8 files also have saving limitations. These file issues come first below, followed by surface and display problems.

## Waypoints and the file

- **Hiding a waypoint drops what other programs added to it.** When the file is saved, a hidden waypoint is moved from its `<wpt>` into an element of GPeeks' own (`gpeeks:hidden` in the `<extensions>` of `<metadata>`). Links, time stamps and other programs' extensions of that waypoint are lost, and do not come back when it is shown again.
- **Other programs do not see hidden waypoints.** A file saved again by another program may no longer have them.
- **A file that is not UTF-8 is spoilt by saving.** GPeeks writes the file as UTF-8 but leaves its XML declaration as it was. A file that says `encoding="ISO-8859-1"` then opens with wrong letters in place of umlauts and accents.
- **A file in UTF-16 cannot be saved.** It opens, but saving fails with a message, and the file stays as it was.
- **A file whose elements carry a prefix is not read.** XML allows `<gpx:trkpt>` in place of `<trkpt>`; GPeeks then finds no track and says that the file has no track or route points.
- **A waypoint whose name is CDATA cannot be renamed.** Where the file has `<name><![CDATA[…]]></name>`, the new name is not written, and the old one is back when the file is opened again.
- **Replace Track writes the waypoints anew.** The waypoints taken over into the new file are written by GPeeks. What other programs had added to them in the old file (links, time stamps, their own extensions) is lost.

## Surface

- **The surface of a stretch can be that of a neighbouring way.** A stretch gets the surface of the nearest way of OpenStreetMap that runs the same direction within 30 m. At crossings, and where a cycle path runs beside a road, that can be the wrong way.
- **A way without a `surface` tag is guessed from its kind:** a road is taken as asphalt, a `track` as gravel, a `path` as ground.

## Elevation profile

- **Waypoint symbols can cover the numbers of the climbs.** The symbols above the profile keep clear of each other and of the labels of cut-offs and stops, but not of the climbs' numbers.

- **A gap between two segments shows as a wall.** The distance does not count the gap, so where the heights on its two sides differ, the profile jumps, and the stretch there has an impossible gradient.

## Map

- **Climb labels can cover place names, kilometre marks and the track.** They keep clear of each other and of the waypoint markers only.
- **A fully covered window draws neither map nor track.** While the window is completely behind others, or the screen is locked, MapKit draws neither the map nor the track; only the markers appear. Seen twice. Whether the window recovers by itself once it is visible again has not been checked.
