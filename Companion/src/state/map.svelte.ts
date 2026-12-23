/** The details sheet of a waypoint, shared by the map, the waypoint list and the timeline. */
import type { RideSession, Timing } from '../lib/forecast.ts';
import type { Waypoint } from '../lib/types.ts';
import { currentPosition } from './location.svelte.ts';
import { duration, offsetMinutes } from '../lib/time.ts';
import { distanceText } from '../lib/numbers.ts';
import { clock as rideClock } from '#ride-runtime';

interface DetailField {
  key: string;
  value: string;
  day?: string;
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

/** Build the details from the latest position, or the plan before the first fix. */
export function pointDetails(
  session: RideSession,
  point: Waypoint,
  timelineTime?: Timing
) {
  const { ride, plan } = session;
  const { distance, name, kind, cutoff, stop } = point;
  const state = currentPosition?.state;
  const live = currentPosition?.forecast();
  const speed = session.speedChanges.at(-1)?.speed;
  const preview =
    !live && state?.distance == null && speed
      ? session.planAtSpeed(speed)
      : null;
  const forecast = live ?? preview;
  const predicted =
    point.id === 'finish'
      ? forecast?.finish
      : forecast?.waypoints.find((row) => row.id === point.id);
  const time =
    timelineTime ??
    predicted ??
    (point.id === 'finish'
      ? plan?.finish
      : plan?.waypoints.find((row) => row.id === point.id));
  const actual = !!(live && predicted);
  const zone = ride.settings?.start || cutoff;
  const rough = predicted && live?.approximate ? '≈ ' : '';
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
  const interval =
    arrival && deadline && time?.margin != null
      ? {
          arrival,
          deadline,
          state: time.state,
          margin: rough + duration(Math.abs(time.margin)).replace(/ 0 min$/, '')
        }
      : null;
  if (!interval) {
    if (arrival) fields.push(arrival);
    else if (time) field('From start', duration(time.elapsed));
    if (deadline) fields.push(deadline);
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
  let position = 'Off track';
  if (distance !== null) {
    if (
      state?.at?.id === point.id ||
      (state?.status === 'finished' && distance === ride.totalDistance)
    )
      position = 'Reached';
    else if (here == null || distance === here)
      position = distanceText(distance) + ' from start';
    else if (distance > here)
      position = 'in ' + rough + distanceText(distance - here);
    else position = distanceText(here - distance) + ' ago';
  }
  return {
    kind: label + ' · ' + position,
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
