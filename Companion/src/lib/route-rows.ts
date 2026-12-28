/** Match route points to forecast times for the timeline, waypoint list and break editor. */
import type { Ride, PointID, Target } from './types.ts';
import type { Forecast, Timing } from './forecast.ts';

/** The shared start pin, even for GPX tracks without waypoints. */
export function routeStart(ride: Ride): Target {
  return {
    ...ride.points[0],
    hidden: false,
    offset: 0,
    id: 'start',
    name: 'Start',
    kind: 'start'
  };
}

/**
 * Match TimelineRow.rows in DeviceRows.swift. The last visible GPX pin at the
 * finish gives it a name and a fallback time. There is only one arrival.
 */
export function routeFinish(ride: Ride) {
  const last = ride.waypoints.findLast((p) => !p.hidden && p.distance !== null);
  const destination = last?.distance === ride.totalDistance ? last : null;
  const cutoff = ride.settings?.cutoff ?? destination?.cutoff;
  const finish: Target = {
    ...ride.points.at(-1)!,
    hidden: false,
    offset: 0,
    name: 'Finish',
    kind: 'finish',
    ...destination,
    distance: ride.totalDistance,
    cutoff,
    unreadableCutoff: cutoff
      ? null
      : (ride.settings?.unreadableCutoff ?? destination?.unreadableCutoff),
    id: 'finish'
  };
  return { finish, destination };
}

/**
 * The timeline and waypoint list share the start, visible points and finish.
 *
 * Off-route waypoints have no place on a distance axis. They remain in the
 * map list. Preserve distinct GPX waypoints at the same intermediate distance.
 */
export function routeRows(ride: Ride) {
  const points = ride.waypoints.filter(
    (p): p is Target =>
      !p.hidden && p.distance !== null && p.distance < ride.totalDistance
  );
  const start = routeStart(ride);
  const { finish } = routeFinish(ride);
  return [start, ...points, finish].map((point, index, list) => {
    const metres = index ? point.distance - list[index - 1].distance : 0;
    return {
      point,
      metres,
      id: point.id
    };
  });
}

/** The forecast rows by waypoint id, the finish included. */
export function timingById(result: Forecast | null): Map<PointID, Timing> {
  if (!result) return new Map();
  const map = new Map(result.waypoints.map((row) => [row.id, row]));
  map.set('finish', result.finish);
  return map;
}
