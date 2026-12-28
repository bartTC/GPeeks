/** Local changes to one import. Missing fields inherit the GPX, null removes a time. */
import type { Ride, Waypoint } from './types.ts';
import { endsStage, waypointKinds } from './waypoints.ts';
import { offsetMinutes } from './time.ts';

/** Only a waypoint's editable fields can override the file. */
export type WaypointEdit = Partial<
  Pick<Waypoint, 'name' | 'kind' | 'note' | 'cutoff'>
>;

/** Stored separately from the original GPX, keyed by its sorted waypoint IDs. */
export interface RideEdits {
  notes?: string;
  start?: string | null;
  cutoff?: string | null;
  waypoints?: Record<number, WaypointEdit>;
}

/** A date and clock for the HTML controls in the offset used in details. */
export function wallTime(seconds: number, reference?: string | null) {
  const offset = reference
    ? offsetMinutes(reference)
    : -new Date(seconds * 1000).getTimezoneOffset();
  return new Date((seconds + offset * 60) * 1000).toISOString().slice(0, 16);
}

/** Preserve seconds and the original zone when only another property changed. */
export function editedTime(
  value: string,
  original: string | null | undefined,
  reference?: string | null
) {
  if (!value) return null;
  if (original && value === wallTime(Date.parse(original) / 1000, reference))
    return original;
  if (!/^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(value)) return undefined;
  const zone = reference?.slice(19);
  const local = value + ':00';
  const date = new Date(local + (zone ?? ''));
  if (
    !Number.isFinite(date.getTime()) ||
    wallTime(date.getTime() / 1000, reference) !== value
  )
    return undefined;
  if (zone) return local + zone;
  const offset = -date.getTimezoneOffset();
  const pad = (n: number) => String(Math.abs(n)).padStart(2, '0');
  return (
    local +
    (offset < 0 ? '-' : '+') +
    pad(Math.trunc(offset / 60)) +
    ':' +
    pad(offset % 60)
  );
}

function validTime(value: unknown): value is string | null {
  return (
    value === null ||
    (typeof value === 'string' &&
      /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:?\d\d)$/.test(value) &&
      Number.isFinite(Date.parse(value)))
  );
}

/** Ignore damaged overrides without losing the underlying ride or other edits. */
export function readEdits(ride: Ride, stored?: RideEdits): RideEdits {
  const result: RideEdits = {};
  if (!stored) return result;
  if (typeof stored.notes === 'string') result.notes = stored.notes;
  if (validTime(stored.start)) result.start = stored.start;
  if (validTime(stored.cutoff)) result.cutoff = stored.cutoff;
  for (const [key, value] of Object.entries(stored.waypoints ?? {})) {
    const id = Number(key);
    const point = ride.waypoints[id - 1];
    if (!value || !point || point.hidden || point.id !== id) continue;
    const fields: WaypointEdit = {};
    if (typeof value.name === 'string' && value.name.trim())
      fields.name = value.name;
    if (waypointKinds.includes(value.kind ?? '')) fields.kind = value.kind;
    if (typeof value.note === 'string' || value.note === null)
      fields.note = value.note;
    if (validTime(value.cutoff)) fields.cutoff = value.cutoff;
    if (Object.keys(fields).length) (result.waypoints ??= {})[id] = fields;
  }
  return result;
}

/** Keep the track and GPS targets by identity. Only edited points need a backup. */
export class RideProperties {
  private readonly original = new Map<
    number,
    WaypointEdit & Pick<Waypoint, 'unreadableCutoff' | 'endsStage'>
  >();
  private readonly settings;
  private readonly notes;
  constructor(private readonly ride: Ride) {
    this.settings = ride.settings;
    this.notes = ride.notes;
  }

  /** Rebuild from the imported fields so removing an override restores its original. */
  apply(edits: RideEdits) {
    const ride = this.ride;
    ride.notes = edits.notes ?? this.notes;
    ride.settings = this.settings;
    if (edits.start !== undefined || edits.cutoff !== undefined) {
      const settings = { ...this.settings };
      if (edits.start !== undefined) {
        settings.start = edits.start;
        settings.unreadableStart = null;
      }
      if (edits.cutoff !== undefined) {
        settings.cutoff = edits.cutoff;
        settings.unreadableCutoff = null;
      }
      ride.settings = settings;
    }
    for (const [id, fields] of this.original)
      Object.assign(ride.waypoints[id - 1], fields);
    for (const [key, fields] of Object.entries(edits.waypoints ?? {})) {
      const id = Number(key);
      const point = ride.waypoints[id - 1];
      if (!this.original.has(id)) {
        const { name, kind, note, cutoff, unreadableCutoff, endsStage } = point;
        this.original.set(id, {
          name,
          kind,
          note,
          cutoff,
          unreadableCutoff,
          endsStage
        });
      }
      Object.assign(point, fields);
      if (fields.kind)
        point.endsStage = endsStage(point.kind, point.stageEnd ?? null);
      if (fields.cutoff !== undefined) point.unreadableCutoff = null;
    }
  }
}
