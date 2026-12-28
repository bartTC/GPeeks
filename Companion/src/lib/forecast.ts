/**
 * Arrival times, breaks and cut-off margins for the rest of a ride.
 *
 * A forecast starts at a position along the track and a clock, and walks the
 * remaining waypoints in order: moving time from the time estimate or a
 * speed the rider set, the planned pause, the rest of a break in progress,
 * and every stop still ahead. Clocks are Unix seconds, durations seconds and
 * positions metres along the track.
 */
import type { Ride, PointID, Waypoint } from './types.ts';
import { routeFinish } from './route-rows.ts';
import { timeEstimate } from './estimate.ts';

/** Total break duration being tried on the wheels, in seconds. */
export interface BreakEdit {
  id: PointID;
  seconds: number;
}

/** A moving average in km/h the rider set, with where and when; the latest is saved with the ride. */
export interface SpeedChange {
  speed: number;
  distance: number;
  now: number;
}
/**
 * Where and when a forecast starts.
 *
 * `departure` is the planned end of the break the rider is at. The
 * `pendingTarget` is the waypoint the rider is heading for: it stays in the
 * forecast even when the position has reached its distance but the rider has
 * not arrived. `approximate` marks times that rest on an uncertain position.
 */
interface ProjectionInput {
  edit?: BreakEdit;
  distance: number;
  now: number | null;
  speed?: number;
  departure?: number | null;
  /** On a second approach, keep the original departure. Null means it was unknown. */
  returnDeparture?: number | null;
  pendingTarget?: PointID | null;
  approximate?: boolean;
}
/**
 * The forecast for one waypoint or the finish.
 *
 * `moving` is the moving time from where the forecast starts, `stops` the
 * breaks before this point, and `elapsed` the whole time, with pause and
 * wait. `arrival`, `departure` and `cutoff` are clocks, null without one.
 * `margin` is the time left before the cut-off, negative when late, and
 * `state` grades it as "ok", "tight" (under 20 minutes) or "late".
 */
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
/**
 * A whole forecast: every remaining waypoint, the next visible one, the
 * finish, and the visible point with the smallest cut-off margin.
 *
 * `wait` is what is left of the current break and `speed` the fixed ride
 * average in km/h. `approximate` says the times rest on an
 * uncertain position, or on an unknown time already spent at a stop.
 */
export interface Forecast {
  waypoints: Timing[];
  next: Timing;
  finish: Timing;
  critical: (Timing & { margin: number }) | null;
  wait: number;
  approximate: boolean;
  speed: number | null;
}

/**
 * Minutes in the finish breakdown. Round successive subtotals so the rows
 * add up even when the current break has a fraction of a minute left.
 */
export function remainingMinutes(
  finish: Pick<Timing, 'moving' | 'elapsed'>,
  pauseFactor = 1
) {
  const moving = Math.round(finish.moving / 60);
  const withAllowance = Math.round((finish.moving * pauseFactor) / 60);
  const total = Math.round(finish.elapsed / 60);
  return {
    moving,
    allowance: withAllowance - moving,
    breaks: total - withAllowance,
    total
  };
}

/**
 * Accept a speed from 0.1 to 99.9 km/h. Speed input uses tenths with a decimal
 * point or comma. Numeric speeds from running pace keep full precision.
 */
function speedKmh(input: number | string, sport?: string) {
  // Pace wheels convert whole seconds per km or mile to an exact speed.
  if (
    sport === 'running' &&
    typeof input === 'number' &&
    input >= 0.1 &&
    input <= 99.9
  )
    return input;
  const text = String(input).trim().replace(',', '.');
  if (!/^\d{1,2}(\.\d)?$/.test(text) || Number(text) < 0.1) {
    throw new RangeError('Enter a moving average from 0.1 to 99.9 km/h.');
  }
  return Number(text);
}

/** Unix seconds of an ISO time, or null. */
function timestamp(iso?: string | null) {
  return iso ? Date.parse(iso) / 1000 : null;
}

/**
 * Runs a forecast from a position and a clock to the finish.
 *
 * The profile distributes moving time along the route at the chosen
 * ride average. Without a profile the rider supplies a constant speed.
 * Pauses and planned stops are separate from moving time. Without a
 * clock, as for a plan with no start time, the rows still have elapsed times
 * but no arrivals or margins.
 *
 * `planning` forecasts the whole plan. Otherwise waypoints at the rider's
 * position count as reached, except the pending target, and a stop there
 * makes the result approximate unless its departure is known: a fix tells
 * where the rider is, never how long they have been there.
 */
function projection(
  ride: Ride,
  estimate: ReturnType<typeof timeEstimate>,
  {
    edit,
    distance,
    now,
    speed,
    departure,
    returnDeparture,
    pendingTarget,
    approximate = false
  }: ProjectionInput,
  planning: boolean
): Forecast {
  const finished = distance === ride.totalDistance;
  const { finish: end } = routeFinish(ride);
  const wait =
    finished || departure == null || now == null
      ? 0
      : Math.max(0, departure - now);
  const origin = estimate?.movingAt(distance, speed) ?? 0;
  const waypoints = [];
  let critical: Forecast['critical'] = null;
  let stops = 0,
    pending = 0;

  /** The forecast for one point; a visible one with the smallest margin so far becomes the critical one. */
  function arrivalAt(
    target: Pick<Waypoint, 'id' | 'hidden' | 'cutoff' | 'stop'> & {
      distance: number | null;
    }
  ): Timing {
    const remaining = target.distance! - distance;
    const moving = estimate
      ? estimate.movingAt(target.distance!, speed) - origin
      : remaining > 0
        ? (remaining * 3.6) / speed!
        : 0;
    const elapsed = moving * (estimate?.pauseFactor ?? 1) + wait + stops;
    const arrival = now === null ? null : now + elapsed;
    // On a second approach, only the wait left after getting back counts.
    let stop = target.id === edit?.id ? edit.seconds : (target.stop ?? 0);
    let leave = arrival === null ? null : arrival + stop;
    if (
      target.id === pendingTarget &&
      returnDeparture !== undefined &&
      arrival !== null
    ) {
      if (returnDeparture === null) approximate = true;
      leave =
        returnDeparture === null ? null : Math.max(arrival, returnDeparture);
      stop = (leave ?? arrival) - arrival;
    }
    pending += stop;
    // Retain a timing for each GPX pin for file comparisons. Only the single
    // finish participates in warnings and navigation at the last distance.
    const atEnd = target.distance === ride.totalDistance;
    const cutoff = timestamp(atEnd ? end.cutoff : target.cutoff);
    const margin =
      cutoff === null || arrival === null ? null : cutoff - arrival;
    const state =
      margin === null
        ? null
        : margin < 0
          ? 'late'
          : margin < 1200
            ? 'tight'
            : 'ok';
    const row = {
      id: target.id,
      distance: target.distance!,
      moving,
      stops,
      elapsed,
      arrival,
      departure: leave,
      cutoff,
      margin,
      state
    };
    if (
      margin !== null &&
      !target.hidden &&
      (!atEnd || target.id === 'finish') &&
      (!critical || margin < critical.margin)
    )
      critical = { ...row, margin };
    return row;
  }

  // At identical distances all arrivals precede all stops. A stop at the
  // finish cannot delay arrival there. Hidden stops still cost time on the Mac.
  let at = null;
  for (const point of ride.waypoints) {
    if (point.distance === null || point.distance < distance) continue;
    if (
      !planning &&
      point.distance === distance &&
      point.id !== pendingTarget
    ) {
      // The fix tells us where the rider is, never how long they have been here.
      const stop = point.id === edit?.id ? edit.seconds : point.stop;
      if (!finished && stop && departure == null) approximate = true;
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
  }
  if (at !== ride.totalDistance) stops += pending;
  const finish = arrivalAt({
    id: 'finish',
    hidden: false,
    distance: ride.totalDistance,
    cutoff: end.cutoff
  });
  const next =
    waypoints.find(
      (row) =>
        !row.hidden &&
        row.distance < ride.totalDistance &&
        (row.distance > distance || row.id === pendingTarget)
    ) ?? finish;
  return {
    waypoints,
    next,
    finish,
    critical,
    wait,
    approximate,
    speed: speed ?? estimate?.average ?? null
  };
}

/**
 * One opened ride with its estimate, its plan and the speeds the rider set.
 *
 * The estimate is worked out once. Editing a break updates the plan from
 * the planned start. `plan` is null without an estimate. `forecast` is then
 * called for every fix and clock tick and is cheap. The latest speed in
 * `speedChanges` sets the ride average for later forecasts, and
 * `onSpeedChange` lets the location state save it. `trail` is when the
 * rider was where, for the colours of the road ridden.
 */
export class RideSession {
  readonly ride: Ride;
  /** Name used in the timeline, settings and GPS status messages. */
  get activity() {
    const sport = this.ride.settings?.sport;
    return sport === 'running' ? 'Run' : sport === 'hiking' ? 'Hike' : 'Ride';
  }
  readonly speedChanges: SpeedChange[] = [];
  /**
   * When the rider was where on this ride since it was opened, in metres and
   * Unix seconds, from the earliest. Points are at least 100 m apart, and
   * where the rider stays there are two: the arrival and the latest time.
   * It is kept in memory only, as no trail is saved.
   */
  readonly trail: { distance: number; time: number }[] = [];
  readonly estimate: ReturnType<typeof timeEstimate>;
  get speed() {
    return this.speedChanges.at(-1)?.speed ?? this.estimate?.average ?? null;
  }
  plan: Forecast | null;
  /** Only the edits to this copy, keyed by waypoint id. Zero removes a GPX stop. */
  readonly breaks: Record<number, number> = {};
  onSpeedChange?: (speed: SpeedChange) => void;
  constructor(ride: Ride, saved?: Record<number, number>) {
    this.ride = ride;
    if (saved) {
      for (const point of ride.waypoints) {
        if (
          typeof point.id !== 'number' ||
          point.hidden ||
          point.distance == null ||
          point.distance >= ride.totalDistance
        )
          continue;
        const seconds = saved[point.id];
        if (
          Number.isSafeInteger(seconds) &&
          seconds >= 0 &&
          seconds % 60 === 0
        ) {
          this.breaks[point.id] = seconds;
          point.stop = seconds || null;
        }
      }
    }
    this.estimate = timeEstimate(ride);
    this.plan = this.previewPlan();
  }

  /** Change a stop on the shared waypoint so every view sees the same plan. */
  setBreak(point: Waypoint, seconds: number) {
    if (
      typeof point.id !== 'number' ||
      !Number.isSafeInteger(seconds) ||
      seconds < 0 ||
      seconds % 60 !== 0
    )
      throw new RangeError('Invalid break');
    this.breaks[point.id] = seconds;
    point.stop = seconds || null;
    this.plan = this.previewPlan();
  }

  /**
   * Notes that the rider was at a distance at a time. A point behind the
   * last one, or earlier, first drops everything past it: a rider who went
   * back, as the simulator lets them, has not been there yet.
   */
  pass(distance: number, time: number) {
    const trail = this.trail;
    while (
      trail.length &&
      (trail.at(-1)!.distance > distance || trail.at(-1)!.time > time)
    )
      trail.pop();
    const last = trail.at(-1),
      prior = trail.at(-2);
    if (!last) trail.push({ distance, time });
    else if (distance === last.distance) {
      if (time === last.time) return;
      // Staying: the arrival is kept and the latest time moves on.
      if (prior?.distance === distance) last.time = time;
      else trail.push({ distance, time });
    } else if (
      prior &&
      prior.distance !== last.distance &&
      distance - prior.distance < 100
    )
      // Moving on within 100 m of the point before: the last one moves.
      trail[trail.length - 1] = { distance, time };
    else trail.push({ distance, time });
  }

  /**
   * The plan from the start with a proposed speed or break, before the first GPS fix.
   *
   * An undated file still gets elapsed times; no departure time is made up.
   */
  previewPlan(speed?: number, edit?: BreakEdit) {
    if (!this.estimate && speed == null) return null;
    return projection(
      this.ride,
      this.estimate,
      {
        distance: 0,
        now: timestamp(this.ride.settings?.start),
        edit,
        speed:
          speed == null ? undefined : speedKmh(speed, this.ride.settings?.sport)
      },
      true
    );
  }

  /**
   * The forecast from the rider's position at the given clock.
   *
   * A speed or a proposed departure passed here is a preview only and is not
   * kept. Every call starts again from the actual clock and position, so the
   * forecast is right even after the phone has been off. Returns null short
   * of the finish when there is neither an estimate nor a speed to go by.
   * Throws a RangeError for a position off this ride or a clock that is not a
   * number.
   */
  forecast({
    edit,
    distance,
    now,
    speed,
    departure,
    returnDeparture,
    approximate,
    pendingTarget
  }: ProjectionInput & { now: number }) {
    if (
      !Number.isFinite(distance) ||
      distance < 0 ||
      distance > this.ride.totalDistance ||
      !Number.isFinite(now) ||
      (departure != null && !Number.isFinite(departure)) ||
      (returnDeparture != null && !Number.isFinite(returnDeparture))
    ) {
      throw new RangeError(
        'Expected a position on this ride and a clock in seconds.'
      );
    }
    const kmh =
      speed == null
        ? this.speedChanges.at(-1)?.speed
        : speedKmh(speed, this.ride.settings?.sport);
    if (!this.estimate && kmh == null && distance < this.ride.totalDistance)
      return null;
    return projection(
      this.ride,
      this.estimate,
      {
        edit,
        distance,
        now,
        speed: kmh,
        departure,
        returnDeparture,
        approximate,
        pendingTarget
      },
      false
    );
  }

  /**
   * Sets the rider's moving average from here on and returns the forecast
   * with it.
   *
   * The change is recorded and reported through `onSpeedChange`. At the
   * finish there is nothing left to apply it to, and it throws.
   */
  applySpeed(
    input: string | number,
    position: Pick<SpeedChange, 'now' | 'distance'>
  ) {
    if (position.distance === this.ride.totalDistance)
      throw new RangeError('Already at the finish.');
    const speed = speedKmh(input, this.ride.settings?.sport);
    const result = this.forecast({ ...position, speed });
    const change = { now: position.now, distance: position.distance, speed };
    this.speedChanges.push(change);
    this.onSpeedChange?.(change);
    return result;
  }
}
