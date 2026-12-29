---
summary: >-
  How Companion follows the progress of a ride and detects its finish when the
  rider leaves the track, turns back or rides a loop.
---

# Ride progress and finish detection

<!--
Keep this article in sync with Companion/tests/app/progress.test.ts.
Each table headed "Situation" uses its level-two heading as the Vitest
describe name and each first-column label as one test name, verbatim.
Add, rename or remove both together. The check compares names only.
Work out expected results independently from the current rules. Proposed
outcomes and the table of proposed states are outside the regression suite.
Run just companion test browser progress.test.ts from the repository root.
-->

Companion can confirm that the rider has reached the finish without a GPS
reading at any intermediate waypoint. The readings cannot establish which roads
the rider took while the app was closed. On a loop, even the start and finish
can have identical coordinates.

A **leg** is the part of the track between two consecutive visible waypoints,
with the start and the finish as the outer ends. A **visit** is a waypoint that
counts as reached, together with the time of the reading that confirmed it. A
**break** is the time planned at a waypoint.

## Progress along the route

An on-track match places the rider on one part of the track. An off-track
reading gives both the distance to the nearest part of the track and the
straight-line distance to the next waypoint. The nearest part of the track can
be several legs ahead.

[GPS positions and waypoint detection](companion-gps.md) gives the rules behind
the tables: which readings are usable, when a reading is on or off the track,
when a waypoint counts as reached or passed, and when a reading that fits two
parts of the track is ambiguous.

| Situation                                 | Route position                                                                                                                        | Waypoints and breaks                                                                 |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| New ride, no GPS reading                  | The plan starts at zero.                                                                                                              | All waypoints are ahead.                                                             |
| First reading off track                   | Progress stays at the start.                                                                                                          | The first visible waypoint remains the target.                                       |
| Further readings off track before joining | Both distances update. Progress stays at zero.                                                                                        | No waypoint counts as passed. Planned breaks still count.                            |
| First match at a distinct start           | The first leg begins.                                                                                                                 | The first waypoint remains ahead.                                                    |
| First match partway along the route       | Progress begins at the matched distance.                                                                                              | Earlier waypoints that meet the passage rule count as passed.                        |
| Rider leaves the track                    | The estimated position stays within the current leg.                                                                                  | The target stays the same.                                                           |
| Rider rejoins the same leg                | The matched distance replaces the estimate.                                                                                           | The next waypoint stays ahead until reached or passed.                               |
| Rider rejoins several legs ahead          | The new match establishes progress.                                                                                                   | Each skipped waypoint that meets the passage rule counts as passed.                  |
| Rider turns back before passage           | More than the outer radius (150 m by default) before the waypoint, both along the track and in a straight line, the approach resumes. | The same waypoint remains the target.                                                |
| Rider returns to a passed waypoint        | The current leg stays active.                                                                                                         | Passage is final. The earlier break can no longer be changed and adds no time ahead. |
| Rider backtracks into the previous leg    | Progress stays at the start of the current leg.                                                                                       | The forecast omits the distance back to the last passed waypoint.                    |
| Rider rejoins the current leg             | The remaining distance is correct again at the waypoint.                                                                              | The forecast includes the elapsed time. The break does not count again.              |
| Stale, inaccurate or ambiguous reading    | The last usable position stands.                                                                                                      | No waypoint is newly reached or passed.                                              |
| App reopens                               | Companion restores the saved position until a fresh reading arrives.                                                                  | Confirmed passages and break edits survive.                                          |
| Ride resets                               | Progress returns to zero.                                                                                                             | Visits and passages clear. Planned breaks and edits remain.                          |

With the default [GPS limits](companion-gps.md), a reading exactly 100 m from
the track is still on track. Passage requires more than 150 m past the waypoint
along the track **and** more than 150 m from it in a straight line. For example,
on a straight road a return 150 m past a stop leaves it as the target. At 151 m
the next leg begins.

Suppose two stops are 44.7 km apart along the track. After passing the first
stop, the rider turns back and rides to a point 2 km before it. The next stop is
now 46.7 km away by road. Companion still counts 44.7 km from the current time,
because progress stays at the first stop, the start of the current leg. The
[forecast](companion-timing.md) is therefore early by the time those 2 km take.
The difference falls to zero as the rider returns to the first stop.

## A waypoint at a figure-eight crossing

An 8 km route passes the same feed station at km 1 and km 5. Both track points
have the exact coordinates of the single GPX waypoint, which has a planned stop
of 30 minutes. Without a
[selected position](file-format.md#a-selected-position-along-the-track), the
[first track point wins the tie](companion-gps.md#matching-a-position-to-a-waypoint),
so the planned stop belongs to km 1. The first row of the table has a selected
position at km 5 instead. All other rows have the stop at km 1. Each GPS reading
still has to identify which part of the track the rider is on, by the rule for
[crossings and parallel roads](companion-gps.md#crossings-and-parallel-roads). A
clear approach is an on-track match that fits one visit only and is at most 30
seconds old at the crossing. The heading is the direction of travel that the
phone reports.

| Situation                                                                         | Route position                                                                      | Waypoint and forecast                                                                 |
| --------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| Stop assigned to the second crossing at km 5                                      | At the first crossing the station is 4 km ahead.                                    | Only the second crossing starts the 30-minute stop.                                   |
| First reading at the crossing, no heading                                         | Both visits fit, so the reading is ambiguous.                                       | No waypoint is reached or passed.                                                     |
| First crossing after a clear approach from km 0.8, 25 seconds earlier             | The recent match identifies km 1.                                                   | The rider reaches the feed station.                                                   |
| Rider continues to km 1.2 on a straight road                                      | The rider is 200 m beyond the station in both measures.                             | With the default limits, passage is final. The finish is 6.8 km ahead.                |
| Second crossing after a clear approach from km 4.8, 25 seconds earlier            | The recent match identifies km 5.                                                   | The finish is 3 km ahead. The stop does not count again.                              |
| Last reading at km 1.2, then the crossing several minutes later without a heading | Either visit still fits. The last usable position stays at km 1.2.                  | The station stays passed. The finish remains the target.                              |
| Next clear reading at km 5.2                                                      | The match resolves the ambiguity.                                                   | The finish is 2.8 km ahead.                                                           |
| First passage unconfirmed, heading identifies km 5                                | The rider is 4 km past the station along the track but 0 m away in a straight line. | The station remains the target, 0 m away, until both distances meet the passage rule. |

## Routes with distinct start and finish points

Once the finish is the target, an unambiguous on-track reading must fall within
the waypoint radius of the finish both along the track and in a straight line.
The finish is the end of the track, so no offset widens the limit along the
track. The default radius is 100 m. Equality counts in both measurements.

| Situation                                               | Evidence available                                                                    | Result                                                                |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| No intermediate waypoints                               | The track has a start and a finish.                                                   | The finish is the first target.                                       |
| Rider follows the route to the finish                   | A reading matches the final approach within the waypoint radius in both measurements. | The ride ends.                                                        |
| Rider takes a shortcut from start to finish             | Off-track readings precede a clear match at the finish.                               | The ride ends at the match.                                           |
| App stays closed between start and finish               | Only the two endpoints were observed.                                                 | The ride ends on the finish reading.                                  |
| First reading at the finish                             | The finish is unambiguous and all earlier waypoints meet the passage rule.            | The ride ends immediately.                                            |
| Nearest point is the finish, but the rider is off track | The reading exceeds the track distance limit, 100 m by default.                       | The ride stays open.                                                  |
| All intermediate waypoints skipped                      | A clear finish reading confirms passage of every earlier waypoint.                    | The ride ends. Arrival times at the skipped waypoints remain unknown. |

## Loops with intermediate waypoints

Loops are a secondary use case. Companion applies the same matching rules to
them as to other routes. A waypoint such as a feed station can establish
progress, but its presence in the GPX alone says nothing about a visit. A
reading at the shared point that fits both ends of the track is ambiguous, and
the last usable position stands.

The **proposed** outcomes in both loop tables are design options. Companion has
no separate rule for completing a loop.

| Situation                                                          | Current behaviour                                              | Proposed outcome                                                  |
| ------------------------------------------------------------------ | -------------------------------------------------------------- | ----------------------------------------------------------------- |
| First reading at the shared start and finish                       | Without a distinguishing direction the match can be ambiguous. | Keep the rider at the start.                                      |
| Repeated readings at the start                                     | Identical ambiguous readings leave progress unchanged.         | Keep the rider at the start.                                      |
| GPS drift towards the final approach                               | A match on the last leg can end the ride prematurely.          | Require evidence that the rider left the start area on the route. |
| First clear match partway around the loop                          | Earlier waypoints can count as passed.                         | Keep the ordinary passage rule.                                   |
| Rider leaves the start off track and returns without a route match | The off-track readings establish no passage.                   | Keep the ride open at the start.                                  |
| Several waypoints passed before returning                          | The return can still match both ends of the track.             | End the ride if the confirmed progress supports a final approach. |
| Last waypoint passed, app reopened at the shared point             | The saved target survives, but the match can remain ambiguous. | Use the confirmed final leg as evidence of arrival.               |
| App closed for the entire loop                                     | Two readings at the same place cannot establish a lap.         | Leave completion undecided.                                       |

## Loops without intermediate waypoints

The finish is the only target from the outset. The last confirmed distance along
the track can therefore be more informative than the target. Companion uses a
previous on-track match for up to 30 seconds to distinguish nearby sections.
After that, the new reading must resolve the match on its own.

| Situation                                                    | Current behaviour                                             | Proposed outcome                                                     |
| ------------------------------------------------------------ | ------------------------------------------------------------- | -------------------------------------------------------------------- |
| First reading at the shared point                            | Both ends can match. A heading can favour the final leg.      | Treat the first reading as the start.                                |
| Rider stays at the start for an hour                         | Elapsed time alone resolves nothing.                          | Keep the ride open.                                                  |
| Rider goes off track and returns without riding on the route | No intermediate on-track position was observed.               | Keep the rider at the start.                                         |
| Clear match midway around the loop                           | Companion saves the distance along the route.                 | Keep the ordinary progress rule.                                     |
| Clear final approach followed by arrival                     | A recent match on the final leg can resolve the shared point. | End the ride.                                                        |
| Last match 222 m before the finish, arrival 10 minutes later | The earlier match is too old to resolve a tie.                | Allow a confirmed final approach to count across the gap.            |
| Last match at km 95 of a 100 km loop, then the shared point  | A gap can leave the return ambiguous.                         | Treat a clear match on the final approach as evidence for finishing. |
| Last match at km 2 of the same loop, then the shared point   | The rider may have turned back or completed the loop.         | Leave completion undecided.                                          |
| Only the start and finish were observed                      | The readings can be identical to those of a stationary rider. | Leave completion undecided.                                          |

The 2 km and 95 km examples illustrate different amounts of evidence. Neither
distance is a threshold. A [saved ride](companion-data.md#data-on-the-device)
holds a single progress record. It contains no GPS trail from which to
reconstruct a lap.

### Possible states for a loop

| Proposed state | Evidence                                                                          | Consequence                               |
| -------------- | --------------------------------------------------------------------------------- | ----------------------------------------- |
| At the start   | No confirmed progress beyond the start area                                       | Keep the ride open.                       |
| Under way      | A clear on-track match away from the start                                        | Retain progress through gaps in readings. |
| Finished       | A clear final approach followed by arrival, or explicit confirmation by the rider | End the ride.                             |

Manual confirmation is an option for an ambiguous return. It is not currently
available. No minimum ride time, percentage of the route or number of GPS
readings has been chosen for loops.
