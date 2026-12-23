/**
 * The numbers of the alarm sheet: preset durations, the link that sets an
 * alarm in Clock, and what a break of that length does to the cut-offs.
 *
 * A web app cannot set an alarm itself. It runs the rider's "GPeeks Alarm"
 * shortcut with a local time, and the shortcut adds the alarm in Clock.
 */
import type { Ride, Waypoint } from './types.ts';
import type { Forecast } from './forecast.ts';
import type { PositionState } from './position.ts';
import { duration } from './time.ts';

type CutoffPoint = Pick<Waypoint, 'id' | 'name' | 'cutoff' | 'distance'>;

/** The `shortcuts://` link that runs the GPeeks Alarm shortcut with an HH:mm time. */
export function shortcutURL(time: string) {
  return (
    'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=' +
    encodeURIComponent(time)
  );
}

/** Local calendar fields for the wheels and the next-day label. */
export function localTime(date: Date) {
  return {
    hour: date.getHours(),
    minute: date.getMinutes(),
    day: date.getDate()
  };
}

/**
 * The next time the phone's clock shows `hour:minute`, today or tomorrow.
 * Returns null for a time skipped when summer time begins.
 */
export function nextAlarm(now: Date, hour: number, minute: number) {
  const target = new Date(now);
  target.setHours(hour, minute, 0, 0);
  if (target <= now) {
    target.setDate(target.getDate() + 1);
    target.setHours(hour, minute, 0, 0);
  }
  return target.getHours() === hour && target.getMinutes() === minute
    ? target
    : null;
}

/** Stage ends and deadlines, plus the destination even without a deadline. */
export function upcomingPoints(ride: Ride) {
  const visible = ride.waypoints.filter(
    (p) => !p.hidden && p.distance !== null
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

/**
 * An alarm here replaces the remaining wait. At a future stop, compare the
 * alarm with the departure there, preserving the approach and other stops.
 * Show the finish and next two deadlines, filling unused places with stage
 * ends in route order.
 */
export function previewCutoffs(
  points: CutoffPoint[],
  result: Forecast | null,
  {
    delay,
    now,
    future
  }: {
    delay: number;
    now: number;
    future: Pick<Waypoint, 'id' | 'stop'> | null;
  },
  time: (seconds: number) => string,
  state: PositionState
) {
  const rows = new Map(result?.waypoints.map((row) => [row.id, row]));
  if (result) rows.set('finish', result.finish);
  const ahead = points.filter((point) => {
    if (result) return rows.has(point.id);
    if (point.id === 'finish' || state.distance == null) return true;
    return (
      point.distance! > state.distance ||
      (point.distance === state.distance &&
        !state.at &&
        point.id === state.target?.id)
    );
  });
  const stops = ahead.slice(0, -1);
  const visible = new Set(stops.filter((p) => p.cutoff).slice(0, 2));
  for (const point of stops) {
    if (visible.size === 2) break;
    visible.add(point);
  }
  const stop = future && rows.get(future.id);
  // Match the resolution of the wheels, so opening at the displayed departure
  // never introduces a rounding difference at a later checkpoint.
  const minute = (seconds: number) => Math.round(seconds / 60) * 60;
  // An old GPX plan can predate today's alarm by days or months.
  const pastDeparture =
    state.distance == null && stop?.departure != null && stop.departure <= now;
  const beforeArrival = (interval: number) =>
    stop?.arrival != null && now + interval < minute(stop.arrival);
  function shiftFor(interval: number) {
    if (!future) return interval - (result?.wait ?? 0);
    if (!stop || pastDeparture || beforeArrival(interval)) return 0;
    // Without a dated start the plan only has durations.
    if (stop.arrival == null) return interval - (future.stop ?? 0);
    return stop.departure == null ? 0 : now + interval - minute(stop.departure);
  }
  // Waypoints at the same distance share an arrival, before any break there.
  const adjustment = (distance: number, shift: number) =>
    stop && distance <= stop.distance ? 0 : shift;
  const shift = shiftFor(delay);
  function risky(interval: number) {
    const change = shiftFor(interval);
    return ahead.some((point) => {
      const row = rows.get(point.id);
      return (
        row?.margin != null && row.margin <= adjustment(row.distance, change)
      );
    });
  }
  const rough = result?.approximate ? '≈ ' : '';
  const items = ahead.reverse().map((point, index) => {
    const row = rows.get(point.id);
    const arrival = (delta: number) => {
      if (!row) return '';
      return (
        rough +
        (row.arrival == null
          ? duration(row.elapsed + delta)
          : time(row.arrival + delta))
      );
    };
    const change = row ? adjustment(row.distance, shift) : 0;
    const remaining = row?.margin == null ? null : row.margin - change;
    return {
      id: point.id,
      name: point.name,
      extra: index > 0 && !visible.has(point),
      current: arrival(0),
      proposed: arrival(change),
      cutoff: point.cutoff ? time(Date.parse(point.cutoff) / 1000) : '',
      margin:
        remaining == null
          ? ''
          : rough +
            duration(Math.abs(remaining)).replace(/ 0 min$/, '') +
            (remaining < 0 ? ' late' : ''),
      urgency:
        remaining == null
          ? ''
          : remaining < 0
            ? 'late'
            : remaining < 1200
              ? 'tight'
              : ''
    };
  });
  // Adjacent hidden stops unfold together at their place on the timeline.
  const groups: { extra: boolean; items: typeof items }[] = [];
  for (const item of items) {
    const previous = groups.at(-1);
    if (item.extra && previous?.extra) previous.items.push(item);
    else groups.push({ extra: item.extra, items: [item] });
  }
  return {
    groups,
    pastDeparture,
    beforeArrival: beforeArrival(delay),
    risky,
    folded: stops.length - visible.size,
    gap: !!items[1]?.extra
  };
}
