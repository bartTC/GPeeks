# Known limitations of Companion

The following limits affect the interpretation of a forecast, the state that can
be recovered after a gap and the integrations available on each platform.

## Differences from the Mac

| Input                                | Effect in Companion                                                                                                                                                       |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Surface data on the Mac              | Surface matches stay on the Mac. Companion assumes asphalt. A manual average can reflect slower conditions across the ride, but cannot localise them to individual roads. |
| Hiking or running settings           | Companion uses a single moving average. The Mac's model for climbing on foot does not run on the phone.                                                                   |
| GPX without a usable cycling profile | Distance remains available. A time estimate requires a manual speed even when the file contains timestamps.                                                               |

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
