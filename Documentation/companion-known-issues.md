# Known limitations of Companion

The following limits affect the interpretation of a forecast, the state that can
be recovered after a gap and the integrations available on each platform.

## Differences from the Mac

**Input**

: **Effect in Companion**

Surface matches available only on the Mac

: The [Mac estimate](known-issues.md#surface) can include matches found after
the last save. Without a usable
[saved surface](companion-speed.md#saved-surface), Companion assumes asphalt for
cycling and firm ground on foot. GPeeks 1.0 ignores saved matches.

GPX without a usable time estimate

: Distance remains available. A time estimate requires a manual speed even when
the file contains timestamps.

The [speed calculation](companion-speed.md) describes the assumptions behind
each estimate.

## Overnight stops

**The forecast carries fatigue into the next stage.** If the athlete recovers
overnight, Companion can overestimate the remaining moving time and understate
the margin before a cut-off. The [speed model](companion-speed.md) uses moving
time from the start of the route to reduce power on the bike or flat speed and
maximum ascent per hour on foot.

For example, at 200 W and a loss of 1% of starting power per riding hour, the
model allows 170 W after 15 hours of riding. The rider stops for 8 hours as
planned. At departure the [live forecast](companion-timing.md) has no waiting
time left to count, but it still assumes 170 W for the start of the next climb.
If the rider can sustain 180 W after sleeping, the climb can take less time than
forecast.

Even when the arrival and departure times are known, an 8-hour stop could mean
sleep or a night spent waiting for repairs. GPS positions cannot tell how much
power the rider regained. The plan would need a separate value for the recovery
expected at that waypoint.

## Gaps and ambiguous positions

- **Background operation.** Location readings stop while the page is hidden. The
  next fix can establish progress past a waypoint without establishing its
  arrival time or the duration of a stop.
- **Repeated roads.** On an out-and-back route a waypoint equally close to two
  recorded points takes the first one at import. Live positions use a separate
  [matching rule](companion-gps.md). After a long gap the same coordinates can
  still identify several legs.
- **Shared start and finish.** On a
  [loop](companion-progress.md#loops-without-intermediate-waypoints), a reading
  near the start can match the final approach and end the ride early. After a
  gap, a genuine return to the same point can remain ambiguous.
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
