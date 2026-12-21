import type { Ride, PointID, Waypoint } from './types.ts';
import { cyclingEstimate } from './cycling.ts';

export interface SpeedChange {
  speed: number;
  distance: number;
  now: number;
}
interface ProjectionInput {
  distance: number;
  now: number | null;
  speed?: number;
  departure?: number | null;
  pendingTarget?: PointID | null;
  approximate?: boolean;
}
export interface Timing {
  id: PointID;
  distance: number;
  moving: number;
  stops: number;
  elapsed: number;
  arrival: number | null;
  departure: number | null;
  cutoff: number | null;
  margin: number | null;
  state: string | null;
  hidden?: boolean;
}
export interface Forecast {
  waypoints: Timing[];
  next: Timing;
  finish: Timing;
  critical: (Timing & { margin: number }) | null;
  wait: number;
  approximate: boolean;
  speed: number | null;
}

function speedKmh(input: number | string) {
  const text = String(input).trim().replace(',', '.');
  if (!/^\d{1,2}(\.\d)?$/.test(text) || Number(text) < 0.1) {
    throw new RangeError('Enter a moving average from 0.1 to 99.9 km/h.');
  }
  return Number(text);
}

function timestamp(iso?: string | null) {
  return iso ? Date.parse(iso) / 1000 : null;
}

// Unix seconds for clocks, seconds for durations, metres along the track.
// A plan without a start can still give elapsed times.
function projection(
  ride: Ride,
  estimate: ReturnType<typeof cyclingEstimate>,
  { distance, now, speed, departure, pendingTarget, approximate = false }: ProjectionInput,
  planning: boolean
): Forecast {
  const finished = distance === ride.totalDistance;
  const wait = finished || departure == null || now == null ? 0 : Math.max(0, departure - now);
  const planned = speed == null ? estimate : null;
  const origin = planned ? planned.movingAt(distance) : 0;
  const waypoints = [];
  let critical: Forecast['critical'] = null;
  let stops = 0;

  function arrivalAt(
    target: Pick<Waypoint, 'id' | 'hidden' | 'cutoff' | 'stop'> & { distance: number | null }
  ): Timing {
    const remaining = target.distance! - distance;
    const moving = planned
      ? planned.movingAt(target.distance!) - origin
      : remaining > 0
        ? (remaining * 3.6) / speed!
        : 0;
    const elapsed = moving * (planned ? planned.pauseFactor : 1) + wait + stops;
    const arrival = now === null ? null : now + elapsed;
    const cutoff = timestamp(target.cutoff);
    const margin = cutoff === null || arrival === null ? null : cutoff - arrival;
    const state = margin === null ? null : margin < 0 ? 'late' : margin < 1200 ? 'tight' : 'ok';
    const row = {
      id: target.id,
      distance: target.distance!,
      moving,
      stops,
      elapsed,
      arrival,
      departure: arrival === null ? null : arrival + (target.stop ?? 0),
      cutoff,
      margin,
      state
    };
    if (margin !== null && !target.hidden && (!critical || margin < critical.margin))
      critical = { ...row, margin };
    return row;
  }

  // At identical distances all arrivals precede all stops. A stop at the
  // finish cannot delay arrival there. Hidden stops still cost time on the Mac.
  let at = null;
  let pending = 0;
  for (const point of ride.waypoints) {
    if (point.distance === null || point.distance < distance) continue;
    if (!planning && point.distance === distance && point.id !== pendingTarget) {
      // The fix tells us where the rider is, never how long they have been here.
      if (!finished && point.stop && departure == null) approximate = true;
      continue;
    }
    if (at !== point.distance) {
      stops += pending;
      pending = 0;
      at = point.distance;
    }
    const row = arrivalAt(point);
    row.hidden = point.hidden;
    waypoints.push(row);
    pending += point.stop ?? 0;
  }
  if (at !== ride.totalDistance) stops += pending;
  const finish = arrivalAt({
    id: 'finish',
    hidden: false,
    distance: ride.totalDistance,
    cutoff: ride.settings?.cutoff
  });
  const next =
    waypoints.find((row) => !row.hidden && (row.distance > distance || row.id === pendingTarget)) ?? finish;
  const average = speed ?? (next.moving > 0 ? ((next.distance - distance) * 3.6) / next.moving : null);
  return { waypoints, next, finish, critical, wait, approximate, speed: average };
}

export class RideSession {
  readonly ride: Ride;
  readonly speedChanges: SpeedChange[] = [];
  readonly estimate: ReturnType<typeof cyclingEstimate>;
  readonly plan: Forecast | null;
  onSpeedChange?: (speed: SpeedChange) => void;
  constructor(ride: Ride) {
    this.ride = ride;
    this.estimate = cyclingEstimate(ride);
    this.plan =
      this.estimate &&
      projection(
        ride,
        this.estimate,
        {
          distance: 0,
          now: timestamp(ride.settings?.start)
        },
        true
      );
  }

  // Preview a manual pace before the first GPS fix. Keep elapsed times
  // available for undated GPX files without inventing a departure time.
  planAtSpeed(speed: number) {
    return projection(
      this.ride,
      this.estimate,
      {
        distance: 0,
        now: timestamp(this.ride.settings?.start),
        speed: speedKmh(speed)
      },
      true
    );
  }

  // A speed or a proposed departure here is a preview only. Always re-anchor
  // at the actual clock and position, even after the phone has been off.
  forecast({ distance, now, speed, departure, approximate, pendingTarget }: ProjectionInput & { now: number }) {
    if (
      !Number.isFinite(distance) ||
      distance < 0 ||
      distance > this.ride.totalDistance ||
      !Number.isFinite(now) ||
      (departure != null && !Number.isFinite(departure))
    ) {
      throw new RangeError('Expected a position on this ride and a clock in seconds.');
    }
    const kmh = speed == null ? this.speedChanges.at(-1)?.speed : speedKmh(speed);
    if (!this.estimate && kmh == null && distance < this.ride.totalDistance) return null;
    return projection(
      this.ride,
      this.estimate,
      { distance, now, speed: kmh, departure, approximate, pendingTarget },
      false
    );
  }

  applySpeed(input: string | number, position: Pick<SpeedChange, 'now' | 'distance'>) {
    if (position.distance === this.ride.totalDistance) throw new RangeError('Already at the finish.');
    const speed = speedKmh(input);
    const result = this.forecast({ ...position, speed });
    const change = { now: position.now, distance: position.distance, speed };
    this.speedChanges.push(change);
    this.onSpeedChange?.(change);
    return result;
  }
}
