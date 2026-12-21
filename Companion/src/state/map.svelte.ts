import type { RideSession, Timing } from '../lib/forecast.ts';
import type { Waypoint } from '../lib/types.ts';
import { currentPosition } from './location.svelte.ts';
import { duration, offsetMinutes } from '../lib/time.ts';
import { distanceText, integer } from '../lib/numbers.ts';

interface DetailField {
  key: string;
  value: string;
  state?: string;
}

export const selected = $state({
  open: false,
  kind: '',
  name: '',
  note: '',
  href: '',
  fields: [] as DetailField[]
});

function clock(seconds: number, reference?: string | null) {
  return new Date((Math.round(seconds / 60) + offsetMinutes(reference)) * 60000).toLocaleString('en-GB', {
    day: 'numeric',
    month: 'short',
    hour: '2-digit',
    minute: '2-digit',
    timeZone: reference ? 'UTC' : undefined
  });
}

export function showDetails(session: RideSession, point: Waypoint, timelineTime?: Timing) {
  const { ride, plan } = session;
  const { distance, name, kind, cutoff, stop } = point;
  const live = currentPosition?.forecast();
  const predicted = point.id === 'finish' ? live?.finish : live?.waypoints.find((row) => row.id === point.id);
  const time = timelineTime ?? predicted ?? plan?.waypoints.find((row) => row.id === point.id);
  const zone = ride.settings?.start || cutoff;
  const rough = predicted && live?.approximate ? '≈ ' : '';
  const label = kind === 'other' ? 'Waypoint' : kind[0].toUpperCase() + kind.slice(1);
  const fields: typeof selected.fields = [];
  function field(key: string, value: string, state?: string | null) {
    fields.push({ key, value, state: state ?? undefined });
  }
  const here = currentPosition?.state.distance ?? null;
  if (distance !== null && here !== null && distance > here) {
    field('Along route', rough + distanceText(distance - here));
  }
  if (time?.arrival != null) {
    field(predicted ? 'Arrival' : 'Planned arrival', rough + clock(time.arrival, zone));
  } else if (time) {
    field('From start', duration(time.elapsed));
  }
  if (cutoff) field('Cut-off', clock(Date.parse(cutoff) / 1000, zone));
  if (point.unreadableCutoff) field('Invalid cut-off', point.unreadableCutoff);
  if (time?.margin != null) {
    field('Margin', rough + duration(Math.abs(time.margin)) + (time.margin < 0 ? ' late' : ''), time.state);
  }
  if (stop) {
    field('Planned break', duration(stop));
    if (time?.departure != null)
      field(predicted ? 'Departure' : 'Planned departure', rough + clock(time.departure, zone));
  }
  const leg = ride.legs.find((leg) => leg.to === distance);
  if (leg)
    field('Leg', distanceText(leg.distance) + (leg.hasElevation ? ' · ↑ ' + integer(leg.ascent) + ' m' : ''));
  if (distance !== null) field('To finish', distanceText(ride.totalDistance - distance));
  if (point.elevation !== null) field('Elevation', integer(point.elevation) + ' m');
  if (point.endsStage) field('Stage end', 'Yes');
  if (kind === 'other' && point.symbol) field('Symbol', point.symbol);
  field('Coordinates', point.lat.toFixed(5) + ', ' + point.lon.toFixed(5));
  const query = new URLSearchParams({ ll: [point.lat, point.lon].join(','), q: name });
  selected.kind = label + ' · ' + (distance === null ? 'Off track' : distanceText(distance));
  selected.name = name;
  selected.note = point.note ?? '';
  selected.fields = fields;
  selected.href = 'https://maps.apple.com/?' + query;
  selected.open = true;
}
