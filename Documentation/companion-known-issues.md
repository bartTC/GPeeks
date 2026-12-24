# Known limitations of Companion

The following limits affect the interpretation of a forecast, the state that can
be recovered after a gap and the integrations available on each platform.

## Differences from the Mac

| Input                              | Effect in Companion                                                                                                                                                                                                                                      |
| ---------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Surface data on the Mac            | The [Mac estimate](known-issues.md#surface) can account for rough ground even with **Show surface** off. The GPX file omits these matches, so Companion assumes asphalt for cycling and firm ground on foot. A manual average applies to the whole ride. |
| GPX without a usable time estimate | Distance remains available. A time estimate requires a manual speed even when the file contains timestamps.                                                                                                                                              |

The [speed calculation](companion-speed.md) describes the assumptions behind
each estimate.

## Gaps and ambiguous positions

- **Background operation.** Location readings stop while the page is hidden. The
  next fix can establish progress past a waypoint without establishing its
  arrival time or the duration of a stop.
- **Repeated roads.** On an out-and-back route a waypoint equally close to two
  recorded points takes the first one at import. Live positions use a separate
  [matching rule](companion-gps.md). After a long gap the same coordinates can
  still identify several legs.
- **Unknown departure.** A first reading during a planned stop may leave the
  remaining wait unknown. A [forecast](companion-timing.md) marked ≈ can
  therefore be early by the time still spent at that stop.

## Device and browser limits

- **Android.** Companion has no integration with an Android alarm app. Its only
  alarm request uses the Apple Shortcuts URL scheme.
- **iPhone.** An [alarm request](companion-alarms.md) can express only the next
  occurrence of a local hour and minute. Companion cannot verify that Clock
  created or enabled the alarm.
- **Offline maps.** The stored GPX supplies the route and waypoints. The
  background map requires a network connection.
- **Retention.** The [local database](companion-data.md) holds a single ride.
  Clearing site data removes both progress and the local copy of the GPX.
