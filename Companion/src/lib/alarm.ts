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

type CutoffPoint = Pick<Waypoint, 'id' | 'name' | 'cutoff' | 'stop'> & {
  distance?: number | null;
};

/**
 * Three preset alarm durations in minutes around a break: two minutes either
 * side of a short break, otherwise steps of about a fifth of it, rounded to
 * five minutes. A 0 for a one-minute break is shown as unavailable.
 */
export function choices(minutes: number) {
  if (minutes <= 5)
    return [minutes === 1 ? 0 : Math.max(1, minutes - 2), minutes, minutes + 2];
  const step = Math.ceil(minutes / 25) * 5;
  return [
    Math.ceil((minutes - step) / 5) * 5,
    minutes,
    Math.floor((minutes + step) / 5) * 5
  ];
}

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

/** A margin as "25 min margin" or "10 min late". */
function marginText(seconds: number) {
  return duration(Math.abs(seconds)) + (seconds < 0 ? ' late' : ' margin');
}

/**
 * The visible waypoints on the track and the finish, for the cut-off list.
 *
 * The finish is left out only when the last waypoint lies at the finish and
 * the route has no other cut-off.
 */
export function upcomingPoints(ride: Ride) {
  const points: CutoffPoint[] = ride.waypoints.filter(
    (p) => !p.hidden && p.distance !== null
  );
  const finish: CutoffPoint = {
    id: 'finish',
    name: 'Finish',
    cutoff: ride.settings?.cutoff
  };
  const last = points.at(-1);
  // A named destination and the route can have different deadlines.
  if (
    last?.distance !== ride.totalDistance ||
    (finish.cutoff && last.cutoff !== finish.cutoff)
  )
    points.push(finish);
  return points;
}

/**
 * What an alarm `delay` seconds from now would do to the cut-offs.
 *
 * A proposed break replaces only the wait already included at this
 * position: at a stop with ten minutes of break left, a 25-minute alarm
 * moves everything by fifteen. All future stops, even hidden ones, are
 * already in the ride forecast. The summary names the tightest cut-off. The
 * list, worked out only when `expanded`, gives the arrival, break and margin
 * of each point ahead, moved by the break only `withAlarm`. Without a
 * forecast it still lists the points ahead of the rider.
 */
export function previewCutoffs(
  points: CutoffPoint[],
  result: Forecast | null,
  delay: number,
  time: (seconds: number) => string,
  withAlarm: boolean,
  expanded: boolean,
  state: PositionState
) {
  const shift = delay - (result?.wait ?? 0);
  const critical = result?.critical;
  const rough = result?.approximate ? '≈ ' : '';
  const margin = critical ? critical.margin - shift : null;
  const name = points.find((p) => p.id === critical?.id)?.name;
  const summary = {
    heading: critical ? 'Tightest cut-off · ' + name : 'Upcoming waypoints',
    margin: critical ? rough + marginText(margin!) : '',
    tight: margin !== null && margin < 1200,
    late: margin !== null && margin < 0
  };
  if (!expanded) return { summary, items: [] };
  const adjustment = withAlarm ? shift : 0;
  const rows = new Map(result?.waypoints.map((row) => [row.id, row]));
  if (result) rows.set('finish', result.finish);
  const items = [];
  for (const point of points) {
    const row = rows.get(point.id);
    if (result && !row) continue;
    if (!result && point.id !== 'finish' && state.distance != null) {
      if (point.distance! < state.distance) continue;
      if (
        point.distance === state.distance &&
        (state.at || point.id !== state.target?.id)
      )
        continue;
    }
    const info = [];
    if (row?.arrival != null)
      info.push('ETA ' + rough + time(row.arrival + adjustment));
    else if (row) info.push('In ' + duration(row.elapsed + adjustment));
    if (point.stop) info.push('Break ' + duration(point.stop));
    const remaining = row?.margin == null ? null : row.margin - adjustment;
    items.push({
      name: point.name,
      critical: critical?.id === point.id,
      info: info.join(' · '),
      cutoff: point.cutoff
        ? 'Cut-off ' + time(Date.parse(point.cutoff) / 1000)
        : '',
      margin: remaining == null ? '' : rough + marginText(remaining),
      urgency:
        remaining == null
          ? ''
          : remaining < 0
            ? 'late'
            : remaining < 1200
              ? 'tight'
              : ''
    });
  }
  return { summary, items };
}
