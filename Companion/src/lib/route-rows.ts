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
 * The timeline and waypoint list share the start, visible points and finish.
 *
 * Off-route waypoints have no place on a distance axis. They remain in the
 * map list. Preserve distinct GPX waypoints at the same track position. A
 * waypoint at the very end of the track becomes the finish row, with its
 * name and details but the route's cut-off first. Keep the GPX destination
 * for its forecast and editable details.
 */
export function routeRows(ride: Ride) {
  const points = ride.waypoints.filter(
    (p): p is Target => !p.hidden && p.distance !== null
  );
  const start = routeStart(ride);
  const last = points.at(-1);
  const destination =
    last?.distance === ride.totalDistance ? points.pop() : null;
  const finish: Target = {
    ...ride.points.at(-1)!,
    hidden: false,
    offset: 0,
    name: 'Finish',
    kind: 'finish',
    ...destination,
    cutoff: ride.settings?.cutoff ?? destination?.cutoff,
    id: 'finish'
  };
  return [start, ...points, finish].map((point, index, list) => {
    const metres = index ? point.distance - list[index - 1].distance : 0;
    return {
      point,
      metres,
      id: point.id,
      destination: point === finish ? destination : null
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
