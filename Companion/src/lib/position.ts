/**
 * Turns GPS fixes into a position along the route.
 *
 * Each fix is checked for age and accuracy, projected onto the track and
 * matched to the leg the rider is on. From that follow the distance ridden,
 * the next waypoint, and whether the rider is at a waypoint, off track or
 * finished. Positions are metres along the track, times Unix seconds. Only
 * the route position is ever saved, never coordinates.
 */
import type { BreakEdit, RideSession } from './forecast.ts';
import type {
  Coordinates,
  Target,
  PointID,
  Waypoint,
  TrackPoint
} from './types.ts';
import { clock } from '#ride-runtime';
import { distanceBetween } from './track.ts';

/** A fix as the Geolocation API delivers it, or the simulator imitates it; `timestamp` is milliseconds. */
export interface Reading {
  timestamp: number;
  coords: Pick<
    GeolocationCoordinates,
    'latitude' | 'longitude' | 'accuracy'
  > & {
    heading?: number | null;
    speed?: number | null;
  };
}
/** Why there is no usable route position at the moment. */
type Issue =
  | 'stale'
  | 'waiting'
  | 'inaccurate'
  | 'ambiguous'
  | 'unavailable'
  | 'timeout'
  | 'denied'
  | 'insecure';
/**
 * What is known about where the rider is.
 *
 * `distance` and `timestamp` stay at the last usable route position while
 * newer fixes cannot be used. `target` is the next waypoint and `at` the one
 * the rider is at. `remaining` is the distance to the target, along the
 * route on the track and in a straight line off it; `offset` is the
 * distance from the track.
 *
 * At a waypoint `distance` is the waypoint's own, so that times and margins
 * count from it. `matched` is the distance as the fix was matched, also past
 * the waypoint: the timeline moves the rider by it, so that the rider glides
 * over the waypoint instead of jumping onto it and off it again.
 */
export interface PositionState {
  status: Issue | 'on-track' | 'off-track' | 'finished';
  distance: number | null;
  matched?: number | null;
  timestamp: number | null;
  accuracy?: number | null;
  offset?: number;
  remaining?: number;
  at?: Target | null;
  target?: Target;
}
/** A state with a usable route position. */
export type Located = PositionState & {
  target: Target;
  distance: number;
  timestamp: number;
};
/** The route position as it is saved; see `RidePosition.snapshot`. */
export type Snapshot = NonNullable<ReturnType<RidePosition['snapshot']>>;
/** The distances of Settings; see `defaultLimits`. */
export type Limits = typeof defaultLimits;

/** Seconds after which a fix is too old to place the rider. */
export const maxAge = 30;
/**
 * The distances of Settings in metres, with their defaults: the largest GPS
 * uncertainty still used, how far from the track still counts as on it, the
 * waypoint radius shared by all waypoints.
 */
export const defaultLimits = {
  maxAccuracy: 50,
  trackLimitMeters: 100,
  arrivalRadiusMeters: 100
};

/** Leave in either direction beyond the waypoint radius plus half of it, capped at 50 m extra. */
function departureRadius(radius: number) {
  return radius + Math.min(radius / 2, 50);
}

const metres = (6371000 * Math.PI) / 180;
const wrap = (degrees: number) =>
  degrees > 180 ? degrees - 360 : degrees < -180 ? degrees + 360 : degrees;
const epsilon = 1e-6; // absorb floating point error at inclusive metre boundaries

/**
 * Why a fix cannot be used, or null.
 *
 * A missing or invalid timestamp, a fix older than `maxAge` or a clock more
 * than a second ahead counts as stale. Coordinates must be finite and in
 * range. Accuracy must be finite and positive. A valid reading above
 * `maxAccuracy` metres counts as inaccurate.
 */
export function qualityIssue(
  position: Reading,
  now = clock.now(),
  maxAccuracy = defaultLimits.maxAccuracy
) {
  const time = position.timestamp / 1000;
  if (!Number.isFinite(time) || time > now + 1 || now - time > maxAge)
    return 'stale';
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

/**
 * Finds where on the track a fix lies.
 *
 * The fix is projected onto each edge between two points of a segment,
 * never across a segment break, in a local tangent plane that unwraps the
 * edge itself at the antimeridian. Every edge within the GPS tolerance (the
 * accuracy, at most 25 m) of the nearest one stays a candidate, so a road
 * that the route takes twice gives two.
 *
 * Beyond `trackLimit` the rider is off track, and the nearest candidate
 * gives the distance; `tied` says that another one far along the route was
 * as near. On the track, candidates are narrowed to those near the previous
 * position (50 m back, 40 m/s forward) and, when moving, to edges that point
 * the way the rider is heading. If candidates more than 50 m apart along the
 * route are left, the position is ambiguous and this returns null.
 */
function project(
  segments: TrackPoint[][],
  fix: Coordinates & {
    time: number;
    accuracy: number;
    heading?: number | null;
    speed?: number | null;
  },
  previous: Located | null,
  trackLimit: number
) {
  const scale = metres * Math.cos((fix.lat * Math.PI) / 180);
  const tolerance = Math.min(fix.accuracy, 25);
  let nearest = Infinity;
  let candidates: {
    distance: number;
    offset: number;
    dx: number;
    dy: number;
  }[] = [];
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
      if ((t === 0 && !approaching) || (t === 1 && i < segment.length - 1))
        continue;
      const offset = Math.hypot(x + t * dx, y + t * dy);
      if (offset > nearest + tolerance) continue;
      if (offset < nearest - tolerance) candidates = [];
      nearest = Math.min(nearest, offset);
      candidates.push({
        distance: a.distance + t * (b.distance - a.distance),
        offset,
        dx,
        dy
      });
    }
  }
  candidates = candidates.filter((p) => p.offset <= nearest + tolerance);
  if (!candidates.length) return null;

  // Outside the corridor we already know the rider is off track. Even
  // identical outward and return legs give a usable distance to the route.
  const limit = trackLimit + epsilon;
  if (nearest > limit) {
    const closest = candidates.find((p) => p.offset === nearest)!;
    const tied = candidates.some(
      (p) => Math.abs(p.distance - closest.distance) > 50
    );
    return { off: true, offset: nearest, distance: closest.distance, tied };
  }
  candidates = candidates.filter((p) => p.offset <= limit);

  // Keep the recent leg at crossings. After a gap, rely on the new fix.
  if (previous && fix.time - previous.timestamp <= maxAge) {
    // Allow 50 m of drift and up to 40 m/s of forward travel.
    const forward = 50 + 40 * (fix.time - previous.timestamp);
    const nearby = candidates.filter(
      (p) =>
        p.distance >= previous.distance - 50 &&
        p.distance <= previous.distance + forward
    );
    if (nearby.length) candidates = nearby;
  }
  if (
    fix.heading != null &&
    Number.isFinite(fix.heading) &&
    (fix.speed ?? 0) > 1
  ) {
    const angle = (fix.heading * Math.PI) / 180;
    const aligned = candidates.filter(
      (p) =>
        p.dx * Math.sin(angle) + p.dy * Math.cos(angle) >
        0.7 * Math.hypot(p.dx, p.dy)
    );
    if (aligned.length) candidates = aligned;
  }
  const best = candidates.reduce((a, b) => (a.offset <= b.offset ? a : b));
  if (candidates.some((p) => Math.abs(p.distance - best.distance) > 50))
    return null;
  return { off: false, distance: best.distance, offset: best.offset };
}

/**
 * Follows one rider along one ride.
 *
 * `targets` are the visible waypoints on the track in order, then the
 * finish; `index` is the target the rider is confirmed to be heading for.
 * `last` is the last usable position and `anchor` the last one on the
 * track, which decides between legs where the route crosses itself. `state`
 * is what the interface shows: an issue on top of the last position, or the
 * position itself. For a stop with a planned break, the departure expected on
 * approach is kept, so the break does not start again once the rider is
 * there.
 */
export class RidePosition {
  session: RideSession;
  targets: Target[];
  index = 0;
  last: Located | null = null;
  anchor: Located | null = null;
  // An off-track reading supplies distances even before the first route match.
  private started = false;
  state!: PositionState;
  limits = defaultLimits;
  expectedStop?: PointID;
  expectedDeparture?: number | null;
  /** The arrival to use for an explicit edit, retained on a second approach. */
  private visit?: { id: PointID; arrival: number };
  constructor(session: RideSession, limits: Partial<Limits> = {}) {
    this.session = session;
    const ride = session.ride;
    this.targets = ride.waypoints.filter(
      (w): w is Target =>
        !w.hidden && w.distance !== null && w.distance < ride.totalDistance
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

  /** Changes the distances; the next fix is judged by them. */
  setLimits(limits: Partial<Limits>) {
    this.limits = { ...defaultLimits, ...this.limits, ...limits };
  }

  /**
   * The route position to save, or null before the first on-track fix.
   *
   * It is one position along the route and the ids of its targets, never the
   * incoming coordinates or a trail. A planned departure is kept only for the
   * stop the rider was heading for.
   */
  snapshot() {
    if (!this.started || !this.last) return null;
    const { distance, timestamp, target, at, status } = this.last;
    return {
      distance,
      timestamp,
      target: target.id,
      at: !!at,
      finished: status === 'finished',
      confirmed: this.targets[this.index].id,
      visited: this.visit?.id === target.id,
      breakArrival:
        this.visit?.id === target.id ? this.visit.arrival : undefined,
      departure: this.expectedStop === target.id ? this.expectedDeparture : null
    };
  }

  /**
   * Takes up a saved position after a reload, as stale until a new fix
   * confirms it. A snapshot that does not fit this ride, such as an unknown
   * target, a distance past it or a time in the future, is ignored.
   */
  restore(saved?: Snapshot | null) {
    if (!saved) return;
    const { distance, timestamp, departure } = saved;
    const index = this.targets.findIndex(
      (point) => point.id === saved.confirmed
    );
    const target = this.targets[index];
    // Older versions could save a provisional target ahead of the confirmed
    // one on a first off-track reading. Such a ride has no progress to resume.
    if (
      !target ||
      target.id !== saved.target ||
      !Number.isFinite(distance) ||
      distance < 0 ||
      distance > target.distance ||
      !Number.isFinite(timestamp) ||
      timestamp <= 0 ||
      timestamp > clock.now() + 1 ||
      (saved.at && distance !== target.distance) ||
      (saved.finished &&
        (target.id !== 'finish' || distance !== target.distance))
    )
      return;
    this.started = true;
    this.index = index;
    if (saved.at || saved.visited) {
      const arrival =
        saved.breakArrival ??
        (departure != null && target.stop
          ? departure - target.stop
          : timestamp);
      this.visit = {
        id: target.id,
        arrival: Number.isFinite(arrival) && arrival > 0 ? arrival : timestamp
      };
    }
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

  /**
   * Reports an issue and keeps the last usable route position, with its
   * original timestamp, so the interface can say where the rider was and
   * when. A finished ride stays finished.
   */
  unavailable(status: Issue, accuracy: number | null = null) {
    if (this.last?.status === 'finished') return this.last;
    this.state = {
      distance: null,
      timestamp: null,
      ...this.last,
      status,
      accuracy
    };
    return this.state;
  }

  /**
   * Takes a new fix and returns the new state.
   *
   * A fix older than the last one is ignored, or reported as stale while
   * waiting for a first new fix. An unusable one becomes an issue, and the
   * rest are matched to the track. On a first fix or after a
   * long gap the rider may be several waypoints ahead; a waypoint counts as
   * passed only once the rider is beyond it both along the route and in a
   * straight line. Once inside a waypoint's radius, stay there until beyond
   * its outer radius. Riding back then reopens the approach to the same
   * point. The distance stays between the last waypoint passed and the
   * next one. An off-track fix never confirms passage.
   */
  update(position: Reading, now = clock.now()) {
    if (this.last?.status === 'finished') return this.last;
    const time = position.timestamp / 1000;
    const {
      latitude: lat,
      longitude: lon,
      accuracy,
      heading,
      speed
    } = position.coords;
    if (
      this.last &&
      time < this.last.timestamp &&
      this.state.status !== 'waiting'
    )
      return this.state;
    const issue = qualityIssue(position, now, this.limits.maxAccuracy);
    if (issue)
      return this.unavailable(issue, issue === 'inaccurate' ? accuracy : null);
    if (this.last && time < this.last.timestamp)
      return this.unavailable('stale');

    const fix = { lat, lon, time, accuracy, heading, speed };
    const limits = this.limits;
    const hit = project(
      this.session.ride.segments,
      fix,
      this.anchor,
      limits.trackLimitMeters
    );
    if (!hit) return this.unavailable('ambiguous', accuracy);
    const { off } = hit;
    // Keep progress stable when the same road occurs twice in the GPX.
    if (hit.tied && this.last) hit.distance = this.last.distance;
    let index = this.index;
    let target = this.targets[index];
    let direct = distanceBetween(fix, target);
    let at = this.last?.at ?? null;

    // A first fix, or one after a long gap, may be several stops ahead.
    // Both directions require separation on the route and in a straight line.
    const radius = limits.arrivalRadiusMeters;
    const leave = departureRadius(radius) + epsilon;
    while (!off && target.id !== 'finish') {
      const progress = hit.distance - target.distance;
      if (progress > leave && direct > leave) {
        target = this.targets[++index];
        direct = distanceBetween(fix, target);
        at = null;
        continue;
      }
      if (progress < -leave && direct > leave) {
        at = null;
      } else if (
        direct <= radius + epsilon &&
        Math.abs(progress) <= radius + target.offset + epsilon
      ) {
        at = target;
        if (this.visit?.id !== target.id) {
          const arrival =
            this.expectedStop === target.id &&
            this.expectedDeparture != null &&
            target.stop
              ? this.expectedDeparture - target.stop
              : time;
          this.visit = { id: target.id, arrival };
        }
      }
      break;
    }

    const finished =
      !off &&
      target.id === 'finish' &&
      direct <= radius + epsilon &&
      target.distance - hit.distance <= radius + epsilon;
    // Until the first match, the nearest edge only gives the track offset.
    // Later off-track estimates stay within the confirmed leg.
    const from = this.targets[index - 1]?.distance ?? 0;
    let distance = Math.max(from, hit.distance);
    if (off && !this.started) distance = 0;
    else if (finished) distance = target.distance;
    else if (at) distance = at.distance;
    else distance = Math.min(distance, target.distance);

    const located: Located = {
      status: finished ? 'finished' : off ? 'off-track' : 'on-track',
      distance,
      matched: finished || off ? distance : Math.max(from, hit.distance),
      offset: hit.offset,
      timestamp: time,
      accuracy,
      target,
      at,
      remaining: off ? direct : Math.max(0, target.distance - distance)
    };
    if (!off) {
      this.started = true;
      this.index = index;
      this.anchor = located;
      this.session.pass(distance, time);
    }
    this.state = this.last = located;
    this.updateDeparture(time);
    return this.state;
  }

  /** Only visible stops still on this ride can change the forecast. */
  canEditBreak(point: Waypoint) {
    return (
      typeof point.id === 'number' &&
      this.targets.findIndex((target) => target === point) >= this.index
    );
  }

  /**
   * An edit changes the total duration. Keep the last predicted arrival at
   * a reached stop, even across removal and undo. Without an approach, only
   * an explicit edit uses the first reading at the waypoint as a starting time.
   */
  editBreak(point: Waypoint, seconds: number, now = clock.now()) {
    if (!this.canEditBreak(point)) return false;
    this.session.setBreak(point, seconds);
    if (this.state.target?.id === point.id) {
      if (this.visit?.id === point.id) {
        this.expectedStop = seconds ? point.id : undefined;
        this.expectedDeparture = seconds ? this.visit.arrival + seconds : null;
      } else {
        this.expectedStop = undefined;
        this.expectedDeparture = null;
        this.updateDeparture(now);
      }
    }
    return true;
  }

  /**
   * Refreshes the planned departure while approaching a stop, including
   * after a change of pace between fixes. Once at the stop, the full break
   * never starts again.
   */
  updateDeparture(time: number) {
    const { status, at, target } = this.state;
    if (
      status === 'on-track' &&
      !at &&
      target?.stop &&
      target.id !== this.visit?.id
    ) {
      this.expectedDeparture = this.forecast(time)?.next.departure;
      this.expectedStop = target.id;
    }
  }

  /** Before the first fix the timeline and both editors use the ride plan. */
  forecastOrPlan(speed?: number, edit?: BreakEdit, now = clock.now()) {
    if (this.state.distance != null) return this.forecast(now, speed, edit);
    const manual = speed ?? this.session.speedChanges.at(-1)?.speed;
    if (!manual && !edit) return this.session.plan;
    return this.session.previewPlan(manual, edit);
  }

  /** Compare at one instant without changing the saved stop or the arrival on approach. */
  previewBreak(point: Waypoint, seconds: number, now: number) {
    const current = this.forecastOrPlan(undefined, undefined, now);
    const proposed = this.forecastOrPlan(
      undefined,
      { id: point.id, seconds },
      now
    );
    const row = proposed?.waypoints.find((row) => row.id === point.id);
    const reached = this.state.at?.id === point.id;
    const arrival =
      reached && this.visit?.id === point.id
        ? this.visit.arrival
        : row?.arrival;
    const departure =
      reached && arrival != null
        ? Math.max(now, arrival + seconds)
        : row?.departure;
    return { current, proposed, arrival, departure, reached };
  }

  /**
   * The forecast from the current state, or null before a usable position.
   * Once finished, it is the forecast at the time of the last fix; while
   * not on the track, it is approximate.
   */
  forecast(now = clock.now(), speed?: number, edit?: BreakEdit) {
    const { distance, status, timestamp, at, target } = this.state;
    if (distance === null || !target || timestamp === null) return null;
    const finished = status === 'finished';
    const visit = this.visit?.id === target.id ? this.visit : null;
    const editing = edit?.id === target.id;
    const stop = editing ? edit.seconds : target.stop;
    let departure =
      this.expectedStop === target.id ? (this.expectedDeparture ?? null) : null;
    if (visit && editing) departure = stop ? visit.arrival + stop : null;
    return this.session.forecast({
      edit,
      distance,
      speed,
      now: finished ? timestamp : now,
      approximate: !finished && status !== 'on-track',
      pendingTarget: at || finished ? null : target.id,
      departure: at ? departure : null,
      returnDeparture: !at && stop && visit ? departure : undefined
    });
  }
}
