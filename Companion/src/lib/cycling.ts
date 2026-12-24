/**
 * The cycling time estimate: how long the bike model takes for each stretch
 * of the track.
 *
 * The model and its numbers match RideModel.swift and TimeEstimate.swift for
 * a track without a surface map. The Companion has no OpenStreetMap data, so
 * every stretch counts as asphalt. Hiking and running have no model here;
 * their forecast needs a speed from the rider.
 */
import type { Ride, RideSettings, TrackPoint } from './types.ts';

/** What the estimate takes for a setting that is missing in the file. */
export const defaults = {
  fatigue: 1,
  maxSpeed: 45,
  offset: 0,
  pauseMinutes: 0
};

// Each bike has a drag area (m²) and rolling resistance on asphalt.
const bikes = {
  road: [0.32, 0.005],
  gravel: [0.38, 0.007],
  loaded: [0.5, 0.008],
  mountain: [0.48, 0.012]
};

/**
 * Steady speed in m/s on a slope after `hours` of riding.
 *
 * Solves the balance of the rider's power against air drag, rolling
 * resistance and gravity by bisection. Power drops with fatigue, never below
 * 60 %, and loses 3 % in the drivetrain. Descents are capped at the maximum
 * speed, 30 % lower on slopes steeper than 8 %, before the rider's offset is
 * added. Never less than 1 m/s, so a wall in the data cannot stall the
 * estimate. The caller checks the rider and bike inputs once per file.
 */
function speedOnSlope(slope: number, hours: number, settings: RideSettings) {
  const [area, rolling] = bikes[settings.bike!];
  const drag = 0.5 * 1.2 * area;
  const resistance =
    (settings.mass! * 9.81 * (slope + rolling)) / Math.sqrt(1 + slope * slope);
  const remaining = Math.max(
    0.6,
    1 - ((settings.fatigue ?? defaults.fatigue) / 100) * hours
  );
  const power = settings.power! * remaining * 0.97;

  // Solve the power balance in m/s. Cap descents before applying the rider's offset.
  let lo = 0;
  let hi = 40;
  for (let i = 0; i < 40; i++) {
    const v = (lo + hi) / 2;
    if (drag * v * v * v + resistance * v < power) lo = v;
    else hi = v;
  }
  if (slope < 0) {
    const limit =
      ((settings.maxSpeed ?? defaults.maxSpeed) / 3.6) *
      (slope < -0.08 ? 0.7 : 1);
    lo = Math.min(lo, limit);
  }
  return Math.max(1, lo + (settings.offset ?? defaults.offset) / 3.6);
}

/**
 * Builds the cycling estimate of a ride, once per file.
 *
 * The track is cut into equal stretches of about 100 m (at most 20,000), at
 * the same boundaries as GPXLoader.gradeSegments. Elevations are
 * interpolated at the boundaries, so a file with sparse heights still gives
 * gradients. The moving time of each stretch adds up into a table, and
 * `movingAt` interpolates within it, so every later forecast is a lookup
 * instead of a new simulation. Fatigue grows with the moving time so far.
 *
 * Requires the rider's cycling settings and at least two elevations.
 * `pauseFactor` adds the planned pause per hour of moving time.
 */
export function cyclingEstimate(ride: Ride) {
  const settings = ride.settings;
  if (!settings?.power || !settings.mass || !settings.bike) return null;
  if (settings.sport && settings.sport !== 'cycling') return null;
  const profile = ride.points.filter(
    (point): point is TrackPoint & { elevation: number } =>
      point.elevation !== null
  );
  if (profile.length < 2 || ride.totalDistance <= 0) return null;
  const count = Math.max(
    1,
    Math.min(20000, Math.floor(ride.totalDistance / 100))
  );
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
  for (let i = 0; i < count; i++) {
    const height = elevation((i + 1) * step);
    const speed = speedOnSlope(
      (height - previous) / step,
      seconds[i] / 3600,
      settings
    );
    seconds[i + 1] = seconds[i] + step / speed;
    previous = height;
  }

  const mean = (ride.totalDistance * 3.6) / seconds[count];
  const average = Math.round(mean * 10) / 10;
  // An extreme GPX correction can put the result outside the picker range.
  if (!Number.isFinite(average) || average < 0.1 || average > 99.9) return null;
  return {
    average,
    pauseFactor: 1 + (settings.pauseMinutes ?? defaults.pauseMinutes) / 60,
    movingAt(distance: number, speed?: number | null) {
      const position = Math.max(0, Math.min(count, distance / step));
      const i = Math.min(count - 1, Math.floor(position));
      const time = seconds[i] + (seconds[i + 1] - seconds[i]) * (position - i);
      // Use the same factor on every stretch. Confirming the displayed
      // tenth keeps the original unrounded plan.
      return speed == null || speed === average ? time : time * (mean / speed);
    }
  };
}
