/** The details sheet of a waypoint, shared by the map, the waypoint list and the timeline. */
import type { RideSession, Timing } from '../lib/forecast.ts';
import type { Waypoint } from '../lib/types.ts';
import { currentPosition } from './location.svelte.ts';
import { duration, offsetMinutes, shortDuration } from '../lib/time.ts';
import { routeFinish } from '../lib/route-rows.ts';
import { settings } from './settings.svelte.ts';
import { clock as rideClock } from '#ride-runtime';

/** A labelled detail with an optional day such as Today or Tomorrow. */
interface DetailField {
  key: string;
  value: string;
  day?: string;
}

/** Two times with the span between them: a cut-off margin or the planned time. */
interface Interval {
  from: DetailField;
  to: DetailField;
  label: string;
  span: string;
  /** The colour of the span: `plan`, or how close the cut-off is. */
  state: string | null;
}

/** Keep the same waypoint object as the tracker and the timeline. */
class Selection {
  current = $state.raw<{
    session: RideSession;
    point: Waypoint;
    timelineTime?: Timing;
  } | null>(null);
}

/** The waypoint whose details are open, if any. */
export const selected = new Selection();

/** Open the shared sheet, using the timeline's timing on the first render. */
export function showDetails(
  session: RideSession,
  point: Waypoint,
  timelineTime?: Timing
) {
  if (
    point.distance === session.ride.totalDistance &&
    typeof point.id === 'number'
  ) {
    const { finish, destination } = routeFinish(session.ride);
    if (point === destination) point = finish;
  }
  selected.current = { session, point, timelineTime };
}

/** A date and time in the offset of an ISO time, or in the phone's zone without one. */
function clockParts(
  seconds: number,
  reference?: string | null,
  relativeTo = rideClock.now()
) {
  const offset = offsetMinutes(reference);
  const date = new Date((Math.round(seconds / 60) + offset) * 60000);
  const today = new Date(relativeTo * 1000 + offset * 60000);
  // Compare local calendar dates even on days with a daylight saving change.
  const day = (d: Date) =>
    Math.floor(
      (d.getTime() - (reference ? 0 : d.getTimezoneOffset() * 60000)) / 86400000
    );
  const days = day(date) - day(today);
  const timeZone = reference ? 'UTC' : undefined;
  const relative = days === 0 || days === 1;
  return {
    day: relative
      ? days === 0
        ? 'Today'
        : 'Tomorrow'
      : date.toLocaleDateString('en-GB', {
          day: 'numeric',
          month: 'short',
          timeZone
        }),
    value: date.toLocaleTimeString('en-GB', {
      hour: '2-digit',
      minute: '2-digit',
      timeZone
    }),
    relative
  };
}

/** A single line for the planned departure and alarm. */
export function clock(
  seconds: number,
  reference?: string | null,
  relativeTo?: number
) {
  const { day, value, relative } = clockParts(seconds, reference, relativeTo);
  return day + (relative ? ' at ' : ', ') + value;
}

/**
 * The planned ride from start to finish, for the details of the start.
 *
 * It stays the plan during the ride. The finish has the live forecast.
 */
function routePlan({ ride, plan }: RideSession) {
  const finish = plan?.finish;
  const cutoff = routeFinish(ride).finish.cutoff;
  const start = ride.settings?.start;
  const zone = start || cutoff;
  const fields: DetailField[] = [];
  const from = start
    ? { key: 'Start', ...clockParts(Date.parse(start) / 1000, zone) }
    : null;
  const interval: Interval | null =
    from && finish?.arrival != null
      ? {
          from,
          to: { key: 'Arrival', ...clockParts(finish.arrival, zone) },
          label: 'Planned time',
          span: shortDuration(finish.elapsed),
          state: 'plan'
        }
      : null;
  if (!interval) {
    if (from) fields.push(from);
    if (finish)
      fields.push({
        key: 'Time to finish',
        value: shortDuration(finish.elapsed)
      });
  }
  fields.push({
    key: 'Distance',
    value: settings.units.distanceText(ride.totalDistance)
  });
  if (ride.hasElevation)
    fields.push({ key: 'Ascent', value: settings.units.short(ride.ascent) });
  if (cutoff)
    fields.push({
      key: 'Finish cut-off',
      ...clockParts(Date.parse(cutoff) / 1000, zone)
    });
  return { interval, fields };
}

/** Build the details from the latest position, or the plan before the first fix. */
export function pointDetails(
  session: RideSession,
  point: Waypoint,
  timelineTime?: Timing
) {
  const { ride, plan } = session;
  const { distance, name, kind, cutoff, stop } = point;
  const state = currentPosition?.state;
  const forecast = currentPosition?.forecastOrPlan();
  const timingId = point.id;
  const predicted =
    timingId === 'finish'
      ? forecast?.finish
      : forecast?.waypoints.find((row) => row.id === timingId);
  const time =
    timelineTime ??
    predicted ??
    (timingId === 'finish'
      ? plan?.finish
      : plan?.waypoints.find((row) => row.id === timingId));
  const actual = state?.distance != null && !!predicted;
  const zone = ride.settings?.start || cutoff;
  const rough = actual && forecast?.approximate ? '≈ ' : '';
  const label =
    kind === 'other' ? 'Waypoint' : kind[0].toUpperCase() + kind.slice(1);
  const fields: DetailField[] = [];
  function field(key: string, value: string) {
    fields.push({ key, value });
  }
  const arrival =
    time?.arrival != null
      ? {
          key: actual ? 'Arrival' : 'Planned arrival',
          ...clockParts(time.arrival, zone)
        }
      : null;
  if (arrival) arrival.value = rough + arrival.value;
  const deadline = cutoff
    ? { key: 'Cut-off', ...clockParts(Date.parse(cutoff) / 1000, zone) }
    : null;
  let interval: Interval | null =
    arrival && deadline && time?.margin != null
      ? {
          from: arrival,
          to: deadline,
          label: time.state === 'late' ? 'Late' : 'Margin',
          span: rough + shortDuration(Math.abs(time.margin)),
          state: time.state
        }
      : null;
  if (!interval) {
    if (arrival) fields.push(arrival);
    else if (time) field('From start', duration(time.elapsed));
    if (deadline) fields.push(deadline);
  }
  if (point.id === 'start') {
    const route = routePlan(session);
    interval = route.interval;
    fields.push(...route.fields);
  }
  if (point.unreadableCutoff) field('Invalid cut-off', point.unreadableCutoff);
  const editable = currentPosition?.canEditBreak(point) ?? false;
  const reached = state?.at?.id === point.id;
  const departure = reached
    ? currentPosition?.expectedDeparture
    : time?.departure;
  const departureLabel = actual || reached ? 'Departure' : 'Planned departure';
  const leave = stop && departure != null ? rough + clock(departure, zone) : '';
  if (stop && !editable) {
    field('Planned break', duration(stop));
    if (leave) field(departureLabel, leave);
  }
  if (kind === 'other' && point.symbol) field('Symbol', point.symbol);
  const query = new URLSearchParams({
    ll: [point.lat, point.lon].join(','),
    q: name
  });
  const here = state?.distance;
  const atStart = point.id === 'start' && !here;
  let position = 'Off track';
  if (distance !== null) {
    if (
      state?.at?.id === point.id ||
      (state?.status === 'finished' && distance === ride.totalDistance)
    )
      position = 'Reached';
    else if (here == null || distance === here)
      position = settings.units.distanceText(distance) + ' from start';
    else if (distance > here)
      position = 'in ' + rough + settings.units.distanceText(distance - here);
    else position = settings.units.distanceText(here - distance) + ' ago';
  }
  return {
    name,
    arrival: time?.arrival,
    note: point.note,
    kind: atStart ? label : label + ' · ' + position,
    interval,
    fields,
    editable,
    stop: stop ?? 0,
    departure: departure ?? null,
    leave,
    apple: 'https://maps.apple.com/?' + query,
    google:
      'https://www.google.com/maps/search/?' +
      new URLSearchParams({ api: '1', query: point.lat + ',' + point.lon })
  };
}
