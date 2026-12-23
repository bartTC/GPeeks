/** Compare the current and proposed arrivals beyond a break being edited. */
import type { Ride, Waypoint } from './types.ts';
import type { Forecast, Timing } from './forecast.ts';
import { timingById } from './route-rows.ts';
import { duration, signedMargin } from './time.ts';

/** A stage end, deadline or finish shown in the break preview. */
type CutoffPoint = Pick<Waypoint, 'id' | 'name' | 'cutoff' | 'distance'>;

/** Stage ends and deadlines, plus the destination even without a deadline. */
export function upcomingPoints(ride: Ride, after: number) {
  const visible = ride.waypoints.filter(
    (p) => !p.hidden && p.distance !== null && p.distance > after
  );
  const last = visible.at(-1);
  const cutoff = ride.settings?.cutoff;
  // Preserve a separate destination deadline if it differs from the route's.
  const destination =
    last?.distance === ride.totalDistance &&
    (!cutoff || last.cutoff === cutoff);
  const points: CutoffPoint[] = visible.filter(
    (p) => p.endsStage || p.cutoff || (destination && p === last)
  );
  if (!destination)
    points.push({
      id: 'finish',
      name: 'Finish',
      cutoff,
      distance: ride.totalDistance
    });
  return points;
}

/** Compare arrivals beyond the edited stop. All stops at one distance share an arrival. */
export function breakRows(
  points: CutoffPoint[],
  current: Forecast | null,
  proposed: Forecast | null,
  time: (seconds: number) => string
) {
  const before = timingById(current);
  const after = timingById(proposed);
  const stops = points.slice(0, -1);
  const visible = new Set(stops.filter((p) => p.cutoff).slice(0, 2));
  for (const point of stops) {
    if (visible.size === 2) break;
    visible.add(point);
  }
  function arrival(row: Timing | undefined, approximate?: boolean) {
    if (!row) return '';
    return (
      (approximate ? '≈ ' : '') +
      (row.arrival == null ? duration(row.elapsed) : time(row.arrival))
    );
  }
  const items = points.toReversed().map((point, index) => {
    const row = after.get(point.id);
    const original = arrival(before.get(point.id), current?.approximate);
    const estimate = arrival(row, proposed?.approximate);
    const margin = row?.margin;
    return {
      id: point.id,
      name: point.name,
      extra: index > 0 && !visible.has(point),
      current: original === estimate ? '' : original,
      proposed: estimate,
      cutoff: point.cutoff ? time(Date.parse(point.cutoff) / 1000) : '',
      margin:
        margin == null
          ? ''
          : (proposed?.approximate ? '≈ ' : '') + signedMargin(margin),
      urgency: row?.state ?? ''
    };
  });
  const groups: { extra: boolean; items: typeof items }[] = [];
  for (const item of items) {
    const previous = groups.at(-1);
    if (item.extra && previous?.extra) previous.items.push(item);
    else groups.push({ extra: item.extra, items: [item] });
  }
  return groups;
}
