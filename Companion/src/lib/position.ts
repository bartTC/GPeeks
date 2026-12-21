import type { RideSession } from './forecast.ts';
import type { Coordinates, Target, PointID, TrackPoint } from './types.ts';
import { clock } from '#ride-runtime';
import { distanceBetween } from './track.ts';

export interface Reading {
  timestamp: number;
  coords: Pick<GeolocationCoordinates, 'latitude' | 'longitude' | 'accuracy'> & {
    heading?: number | null;
    speed?: number | null;
  };
}
type Issue =
  'stale' | 'waiting' | 'inaccurate' | 'ambiguous' | 'unavailable' | 'timeout' | 'denied' | 'insecure';
export interface PositionState {
  status: Issue | 'on-track' | 'off-track' | 'finished';
  distance: number | null;
  timestamp: number | null;
  accuracy?: number | null;
  offset?: number;
  remaining?: number;
  at?: Target | null;
  target?: Target;
}
export type Located = PositionState & { target: Target; distance: number; timestamp: number };
export type Snapshot = NonNullable<ReturnType<RidePosition['snapshot']>>;
export type Limits = typeof defaultLimits;

export const maxAge = 30; // seconds
export const defaultLimits = {
  maxAccuracy: 50,
  trackLimitMeters: 100,
  arrivalRadiusMeters: 100,
  breakRadiusMeters: 100,
  departureBufferMeters: 50
};
const metres = (6371000 * Math.PI) / 180;
const wrap = (degrees: number) => (degrees > 180 ? degrees - 360 : degrees < -180 ? degrees + 360 : degrees);
const epsilon = 1e-6; // absorb floating point error at inclusive metre boundaries

export function qualityIssue(position: Reading, now = clock.now(), maxAccuracy = defaultLimits.maxAccuracy) {
  const time = position.timestamp / 1000;
  if (!Number.isFinite(time) || time > now + 1 || now - time > maxAge) return 'stale';
  const { latitude, longitude, accuracy } = position.coords;
  if (
    !Number.isFinite(latitude) ||
    Math.abs(latitude) > 90 ||
    !Number.isFinite(longitude) ||
    Math.abs(longitude) > 180 ||
    !Number.isFinite(accuracy) ||
    accuracy <= 0
  )
    return 'unavailable';
  return accuracy > maxAccuracy ? 'inaccurate' : null;
}

// Project onto individual GPX edges, never across a segment break. Use a
// local tangent plane and unwrap the edge itself at the antimeridian.
function project(
  segments: TrackPoint[][],
  fix: Coordinates & { time: number; accuracy: number; heading?: number | null; speed?: number | null },
  previous: Located | null,
  trackLimit: number
) {
  const scale = metres * Math.cos((fix.lat * Math.PI) / 180);
  const tolerance = Math.min(fix.accuracy, 25);
  let nearest = Infinity;
  let candidates: { distance: number; offset: number; dx: number; dy: number }[] = [];
  for (const segment of segments) {
    let previousT = 1;
    for (let i = 1; i < segment.length; i++) {
      const a = segment[i - 1],
        b = segment[i];
      const x = wrap(a.lon - fix.lon) * scale,
        y = (a.lat - fix.lat) * metres;
      const dx = wrap(b.lon - a.lon) * scale,
        dy = (b.lat - a.lat) * metres;
      const length2 = dx * dx + dy * dy;
      if (!length2) continue;
      const t = Math.min(1, Math.max(0, -(x * dx + y * dy) / length2));
      // Many neighbouring endpoints can be nearly equidistant from a rider
      // far off a straight road. Only a local minimum is a competing match.
      const approaching = previousT === 1;
      previousT = t;
      if ((t === 0 && !approaching) || (t === 1 && i < segment.length - 1)) continue;
      const offset = Math.hypot(x + t * dx, y + t * dy);
      if (offset > nearest + tolerance) continue;
      if (offset < nearest - tolerance) candidates = [];
      nearest = Math.min(nearest, offset);
      candidates.push({ distance: a.distance + t * (b.distance - a.distance), offset, dx, dy });
    }
  }
  candidates = candidates.filter((p) => p.offset <= nearest + tolerance);
  if (!candidates.length) return null;

  // Outside the corridor we already know the rider is off track. Even
  // identical outward and return legs give a usable distance to the route.
  const limit = trackLimit + epsilon;
  if (nearest > limit) {
    const closest = candidates.find((p) => p.offset === nearest)!;
    const tied = candidates.some((p) => Math.abs(p.distance - closest.distance) > 50);
    return { off: true, offset: nearest, distance: closest.distance, tied };
  }
  candidates = candidates.filter((p) => p.offset <= limit);

  // Keep the recent leg at crossings. After a gap, rely on the new fix.
  if (previous && fix.time - previous.timestamp <= maxAge) {
    // Allow 50 m of drift and up to 40 m/s of forward travel.
    const forward = 50 + 40 * (fix.time - previous.timestamp);
    const nearby = candidates.filter(
      (p) => p.distance >= previous.distance - 50 && p.distance <= previous.distance + forward
    );
    if (nearby.length) candidates = nearby;
  }
  if (fix.heading != null && Number.isFinite(fix.heading) && (fix.speed ?? 0) > 1) {
    const angle = (fix.heading * Math.PI) / 180;
    const aligned = candidates.filter(
      (p) => p.dx * Math.sin(angle) + p.dy * Math.cos(angle) > 0.7 * Math.hypot(p.dx, p.dy)
    );
    if (aligned.length) candidates = aligned;
  }
  const best = candidates.reduce((a, b) => (a.offset <= b.offset ? a : b));
  if (candidates.some((p) => Math.abs(p.distance - best.distance) > 50)) return null;
  return { off: false, distance: best.distance, offset: best.offset };
}

export class RidePosition {
  session: RideSession;
  targets: Target[];
  index = 0;
  last: Located | null = null;
  anchor: Located | null = null;
  state!: PositionState;
  limits = defaultLimits;
  expectedStop?: PointID;
  expectedDeparture?: number | null;
  constructor(session: RideSession, limits: Partial<Limits> = {}) {
    this.session = session;
    const ride = session.ride;
    this.targets = ride.waypoints.filter(
      (w): w is Target => !w.hidden && w.distance !== null && w.distance < ride.totalDistance
    );
    this.targets.push({
      ...ride.points.at(-1)!,
      hidden: false,
      offset: 0,
      kind: 'finish',
      id: 'finish',
      name: 'Finish'
    });
    this.unavailable('waiting');
    this.setLimits(limits);
  }

  setLimits(limits: Partial<Limits>) {
    this.limits = { ...defaultLimits, ...this.limits, ...limits };
  }

  // Persist one route position, never the incoming coordinates or a trail.
  snapshot() {
    if (!this.last) return null;
    const { distance, timestamp, target, at, status } = this.last;
    return {
      distance,
      timestamp,
      target: target.id,
      at: !!at,
      finished: status === 'finished',
      confirmed: this.targets[this.index].id,
      departure: this.expectedStop === target.id ? this.expectedDeparture : null
    };
  }

  restore(saved?: Snapshot | null) {
    if (!saved) return;
    const { distance, timestamp, departure } = saved;
    const index = this.targets.findIndex((point) => point.id === saved.confirmed);
    const target = this.targets.find((point) => point.id === saved.target);
    if (
      !target ||
      index < 0 ||
      !Number.isFinite(distance) ||
      distance < 0 ||
      distance > target.distance ||
      !Number.isFinite(timestamp) ||
      timestamp <= 0 ||
      timestamp > clock.now() + 1 ||
      (saved.at && distance !== target.distance) ||
      (saved.finished && (target.id !== 'finish' || distance !== target.distance))
    )
      return;
    this.index = index;
    if (departure != null && Number.isFinite(departure) && target.stop) {
      this.expectedStop = target.id;
      this.expectedDeparture = departure;
    }
    this.last = this.state = {
      status: saved.finished ? 'finished' : 'stale',
      target,
      distance,
      timestamp,
      at: saved.at ? target : null,
      remaining: target.distance - distance
    };
  }

  // Keep only the last usable route position, with its original timestamp.
  unavailable(status: Issue, accuracy: number | null = null) {
    if (this.last?.status === 'finished') return this.last;
    this.state = { distance: null, timestamp: null, ...this.last, status, accuracy };
    return this.state;
  }

  update(position: Reading, now = clock.now()) {
    if (this.last?.status === 'finished') return this.last;
    const time = position.timestamp / 1000;
    const { latitude: lat, longitude: lon, accuracy, heading, speed } = position.coords;
    if (this.last && time < this.last.timestamp && this.state.status !== 'waiting') return this.state;
    const issue = qualityIssue(position, now, this.limits.maxAccuracy);
    if (issue) return this.unavailable(issue, issue === 'inaccurate' ? accuracy : null);
    if (this.last && time < this.last.timestamp) return this.unavailable('stale');

    const fix = { lat, lon, time, accuracy, heading, speed };
    const limits = this.limits;
    const hit = project(this.session.ride.segments, fix, this.anchor, limits.trackLimitMeters);
    if (!hit) return this.unavailable('ambiguous', accuracy);
    const { off } = hit;
    // Keep progress stable when the same road occurs twice in the GPX.
    if (hit.tied && this.last) hit.distance = this.last.distance;
    let index = off && this.last ? this.targets.indexOf(this.last.target) : this.index;
    let target = this.targets[index];
    let direct = distanceBetween(fix, target);
    let at = this.last?.at ?? null;

    // A first fix, or one after a long gap, may be several stops ahead.
    // Leaving requires both direct separation and progress on the outgoing leg.
    while (target.id !== 'finish') {
      const radius = target.stop ? limits.breakRadiusMeters : limits.arrivalRadiusMeters;
      const leave = radius + limits.departureBufferMeters;
      const progress = hit.distance - target.distance;
      if ((!off || !this.last) && progress > leave + epsilon && direct > leave + epsilon) {
        target = this.targets[++index];
        direct = distanceBetween(fix, target);
        at = null;
        continue;
      }
      if (!off && direct <= radius + epsilon && Math.abs(progress) <= radius + target.offset + epsilon) {
        at = target;
      }
      break;
    }

    const finished =
      !off &&
      target.id === 'finish' &&
      direct <= limits.arrivalRadiusMeters + epsilon &&
      target.distance - hit.distance <= limits.arrivalRadiusMeters + epsilon;
    // Keep an off-track estimate on the current leg. It must not consume
    // a stop just because a different part of the track is closer.
    // A first off-track estimate is provisional. It cannot confirm passage.
    if (!off) this.index = index;
    const from = this.targets[index - 1]?.distance ?? 0;
    let distance = Math.max(from, hit.distance);
    if (finished) distance = target.distance;
    else if (at) distance = at.distance;
    else distance = Math.min(distance, target.distance);

    const located: Located = {
      status: finished ? 'finished' : off ? 'off-track' : 'on-track',
      distance,
      offset: hit.offset,
      timestamp: time,
      accuracy,
      target,
      at,
      remaining: off ? direct : Math.max(0, target.distance - distance)
    };
    if (!off) this.anchor = located;
    this.state = this.last = located;
    this.updateDeparture(time);
    return this.state;
  }

  // Refresh a planned departure on approach, including a change of pace
  // between fixes. Once at the stop, never restart the full break.
  updateDeparture(time: number) {
    const { status, at, target } = this.state;
    if (status === 'on-track' && !at && target?.stop) {
      this.expectedDeparture = this.forecast(time)?.next.departure;
      this.expectedStop = target.id;
    }
  }

  forecast(now = clock.now(), speed?: number) {
    const { distance, status, timestamp, at, target } = this.state;
    if (distance === null || !target || timestamp === null) return null;
    const finished = status === 'finished';
    return this.session.forecast({
      distance,
      speed,
      now: finished ? timestamp : now,
      approximate: !finished && status !== 'on-track',
      pendingTarget: at || finished ? null : target.id,
      departure: at && this.expectedStop === at.id ? this.expectedDeparture : null
    });
  }
}
