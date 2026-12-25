/** Cumulative moving times for every sport, matching TimeEstimate.swift. */
import type { Ride, TrackPoint } from './types.ts';
import { speedOnSlope, type Balance, type Physics } from './cycling.ts';
import { footSpeed, onFoot, type FootBalance } from './foot.ts';
import { stretchCount, type Surface } from './surface.ts';

/** One integration step, in metres, seconds, m/s and watts. */
export type Stretch = (Balance | FootBalance) & {
  from: number;
  to: number;
  surface: Surface;
  height: number;
  slope: number;
  start: number;
  seconds: number;
  speed: number;
};

/**
 * Builds the time estimate of a ride, once per file.
 *
 * The track is cut into equal stretches of about 100 m (at most 20,000), at
 * the same boundaries as GPXLoader.gradeSegments. Elevations are
 * interpolated at the boundaries, so a file with sparse heights still gives
 * gradients. The moving time of each stretch adds up into a table, and
 * `movingAt` interpolates within it, so every later forecast is a lookup
 * instead of a new simulation. Fatigue grows with the moving time so far.
 *
 * Requires at least two elevations. Cycling also needs power, mass and bike.
 * `pauseFactor` adds the planned pause per hour of moving time.
 */
export function timeEstimate(
  ride: Ride,
  options?: { physics?: Physics; trace?: (stretch: Stretch) => void }
) {
  const settings = ride.settings;
  if (!settings) return null;
  const foot = onFoot(settings.sport);
  if (!foot && (!settings.power || !settings.mass || !settings.bike))
    return null;
  const profile = ride.points.filter(
    (point): point is TrackPoint & { elevation: number } =>
      point.elevation !== null
  );
  if (profile.length < 2 || ride.totalDistance <= 0) return null;
  const count = stretchCount(ride.totalDistance);
  const step = ride.totalDistance / count;
  let index = 0;
  function elevation(distance: number) {
    while (index < profile.length - 2 && profile[index + 1].distance < distance)
      index++;
    const a = profile[index];
    const b = profile[index + 1];
    if (b.distance <= a.distance) return a.elevation;
    const t = Math.max(
      0,
      Math.min(1, (distance - a.distance) / (b.distance - a.distance))
    );
    return a.elevation + (b.elevation - a.elevation) * t;
  }

  const seconds = new Float64Array(count + 1);
  let previous = elevation(0);
  let balance!: Balance | FootBalance;
  const inspect = options?.trace
    ? (value: Balance | FootBalance) => {
        balance = value;
      }
    : undefined;
  for (let i = 0; i < count; i++) {
    const height = elevation((i + 1) * step);
    const slope = (height - previous) / step;
    const ground = ride.surface?.[i];
    const speed = foot
      ? footSpeed(slope, seconds[i] / 3600, settings, inspect, ground)
      : speedOnSlope(
          slope,
          seconds[i] / 3600,
          settings,
          options?.physics,
          inspect,
          ground
        );
    if (options?.trace)
      options.trace({
        ...balance,
        surface: ground ?? 'unknown',
        from: i * step,
        to: (i + 1) * step,
        height: previous,
        slope,
        start: seconds[i],
        seconds: step / speed,
        speed
      });
    seconds[i + 1] = seconds[i] + step / speed;
    previous = height;
  }

  const mean = (ride.totalDistance * 3.6) / seconds[count];
  // A second per km or mile cannot be represented by tenths of a km/h.
  const average =
    settings.sport === 'running' ? mean : Math.round(mean * 10) / 10;
  // An extreme GPX correction can put the result outside the picker range.
  if (!Number.isFinite(average) || average < 0.1 || average > 99.9) return null;
  return {
    average,
    pauseFactor: 1 + (settings.pauseMinutes ?? 0) / 60,
    movingAt(distance: number, speed?: number | null) {
      const position = Math.max(0, Math.min(count, distance / step));
      const i = Math.min(count - 1, Math.floor(position));
      const time = seconds[i] + (seconds[i + 1] - seconds[i]) * (position - i);
      // Use the same factor on every stretch. Confirming the displayed
      // average keeps the original unrounded plan.
      return speed == null || speed === average ? time : time * (mean / speed);
    }
  };
}
