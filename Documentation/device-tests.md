---
summary: >-
  How to test what a cycling computer or its app keeps of a GPeeks route after a
  FIT or GPX import, and how to report it.
---

# Device compatibility tests

This guide explains how to test an import of a GPeeks route on a cycling
computer or in its app, and how to report the result. The reports show which
file formats and waypoint types preserve waypoint names, symbols and positions,
and which devices display planned stops and cut-offs.

A test has three steps and needs no ride:

1. [Download the test route](#download-the-test-route) and
   [import it](#test-one-file-at-a-time) into the cycling computer or its app.
2. [Photograph](#what-to-photograph) what the app and the device show in the
   route preview, the screen with the imported route before navigation starts.
3. [Give the photos to an AI assistant](#report) together with the report
   prompt. It reads them, asks about anything unclear and writes the report for
   you to check and post as a GitHub issue.

## Download the test route

**Please test both FIT and GPX.** The files contain the same 15 km route and 22
waypoints, but the waypoints, symbols and timers you see can vary by format.
Create a separate report for each import.

- [GPeeks Compatibility Test.fit](../Fixtures/devices/GPeeks%20Compatibility%20Test.fit)
  includes distances for two visits to the same location, a planned break and
  two cut-offs.
- [GPeeks Compatibility Test.gpx](../Fixtures/devices/GPeeks%20Compatibility%20Test.gpx)
  uses standard GPX fields for waypoint names, types and coordinates.

The 22 waypoints are the 17 symbol checks from 0.50 km to 8.50 km, three offsets
at km 10 and the two visits `OUT` and `BACK`. The finish is not a waypoint.

**For Garmin Edge, prefer FIT.** Its waypoint types and timer fields are
optimised for Garmin. Other devices may handle these fields differently, so
please try both formats even if the first import succeeds.

## Test one file at a time

1. Import either file directly. If the import fails, capture the error and the
   step where it occurred. You can still [report the result](#report).
2. If you use the manufacturer's app or website, save the route and take
   screenshots there before syncing. Label any screenshots taken before saving.
3. Transfer the route to the cycling computer and photograph the route preview
   without starting navigation. A report from the app or website alone is also
   useful.
4. Repeat with the other file using the same transfer method if possible. Keep
   the images separate by format and by source.

A report covers one file and one transfer method. Within it, the app or website
before sync and the device after the transfer can both appear as two stages. A
report can also cover the app or the device alone.

## What to photograph

Capture as much detail as each view allows. Take overlapping close-ups so names,
symbols and values are readable. Skip views that are unavailable.

- **Route overview.** Include the full title, distance, ascent and elevation
  profile. The course is 15 km with 0 m of ascent, at a constant 100 m
  elevation. Show the waypoint markers on the profile if available.
- **Waypoint list.** Capture the whole list from start to finish, including
  icons and type labels. Open the first waypoint at 0.50 km. Is the full name
  `Water 123456789-END` visible, including `-END`?
- **Map.** Include all waypoint markers. If there is no list, open the waypoint
  details to show names and symbols. If the map shows no waypoints, tell the
  [AI assistant](#report) when you send the photos.
- **Map at km 10.** Zoom in on the three markers if visible. `Offset 0 m` is on
  the track. `Offset 10 m` and `Offset 50 m` are 10 m and 50 m east of it.
  Include the track in the photo so the spacing is visible.
- **FIT only.** Capture the distances for `OUT` (12.30 km) and `BACK` (14.70
  km). They share the same coordinates. Open their details and the finish to
  show any timer labels and values. Look for a 3-minute break at `OUT`, a
  60-minute cut-off at `BACK` and a 75-minute cut-off at the finish. The planned
  start is 06:00 on 23 July 2027 (+02:00). The cut-offs count from that start:
  60 minutes is 07:00 at `BACK`, 75 minutes is 07:15 at the finish.

<details id="original-waypoints">
<summary>Original names and types for the 17 symbol checks</summary>

| km  | Waypoint name       | GPX type              | FIT type     |
| --- | ------------------- | --------------------- | ------------ |
| 0.5 | Water 123456789-END | Water                 | Water        |
| 1.0 | Plain               | Generic               | Generic      |
| 1.5 | Unknown             | Zeta99                | Generic      |
| 2.0 | 04 Food             | Food                  | Food         |
| 2.5 | 05 Water            | Water                 | Water        |
| 3.0 | 06 Shop             | Convenience Store     | Store        |
| 3.5 | 07 Toilet           | Restroom              | Toilet       |
| 4.0 | 08 Lodging          | Lodging               | Lodging (93) |
| 4.5 | 09 Camping          | Campground            | Campsite     |
| 5.0 | 10 Checkpoint       | Control               | Checkpoint   |
| 5.5 | 11 Summit           | Summit                | Summit       |
| 6.0 | 12 Danger           | Danger                | Danger       |
| 6.5 | 13 Parking          | Parking               | Generic      |
| 7.0 | 14 Ferry            | Ferry                 | Transport    |
| 7.5 | 15 Transport        | Ground Transportation | Transport    |
| 8.0 | 16 Gas Station      | Gas Station           | Generic      |
| 8.5 | 17 Other            | Generic               | Generic      |

The 93 beside Lodging is the number of the course point type that the FIT file
uses for lodging.

</details>

## Report

1. Copy the [report prompt](../Fixtures/devices/compatibility-prompt.txt) into a
   new chat with an AI assistant that can read images. Use a separate chat for
   each format.
2. Say which file you imported and how it reached the device: through the app or
   website, directly, or both. Attach the images for that file, identifying the
   app or website and the device. Crop out account details and private locations
   before sharing.
3. Answer any follow-up questions. Check the title and report against your
   observations before posting. GitHub issues are public.
4. [Create a GitHub issue](https://github.com/bartTC/GPeeks/issues/new) and
   paste in the title and report for this import.
