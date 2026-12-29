---
summary: >-
  What the FIT course holds that Export for Device writes beside the GPX file
  for a Garmin Edge: which parts of the plan go into which FIT messages and
  fields.
---

# The FIT course for a Garmin Edge

For the `profile` `garmin_edge_1050` in
[the settings of the route](file-format.md#the-settings-of-the-route), Export
for Device writes two files of one name: the GPX file, and a FIT course for the
device. The course is a copy. GPeeks does not open it, and the plan stays in the
GPX file. [Garmin Edge](garmin-edge.md) says what Garmin Connect keeps of each
file.

## Messages and fields

| From the plan              | FIT message       | Fields                                                                 |
| -------------------------- | ----------------- | ---------------------------------------------------------------------- |
| Name of the route, sport   | Course (31)       | `name`, `sport`                                                        |
| Cut-off at the finish      | Course (31)       | field 9, in milliseconds from the planned start                        |
| A track point              | Record (20)       | position, `altitude`, `distance`, `timestamp`                          |
| A waypoint                 | Course Point (32) | `name`, `type`, position, and `distance` and `timestamp` of its record |
| Planned stop of a waypoint | Course Point (32) | field 15, in milliseconds                                              |
| Cut-off of a waypoint      | Course Point (32) | field 13, in milliseconds from the planned start                       |

## From the plan to the course

- **Times.** FIT wants a time on every record. It is the planned start plus the
  [time estimate](time-estimate.md) up to that track point, and at least a
  second after the record before it. Without a planned start the times count
  from the moment of the export.
- **Cut-offs.** The course has no times of day: a cut-off is the time from the
  planned start to it. A cut-off is left out of the course when the route has no
  planned start, and when it is not after the start. It stays in the GPX file.
- **Waypoints.** A waypoint is at the record nearest to its place along the
  track, which is how the course says at which pass of a place it stands. The
  name is written in full. A waypoint without a place along the track is at the
  track point nearest to it. A hidden waypoint is in the course only with
  `includehidden`. The notes are not in the course.
- **Types.** Each kind has the course point type that Garmin Connect exported
  for it: its name is in the next-to-last column of
  [Types and symbols](garmin-edge.md#types-and-symbols), and its number in the
  last one. A ferry is written as Transport, and parking, a gas station and any
  other waypoint as Generic.
- **Track.** A track of several segments is one line in the course.

## Code reference

`FITCourse.swift` writes the course, and `FITCourseTests` checks its messages
and fields.
