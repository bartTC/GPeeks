import type { Ride, RideSettings, TrackPoint } from './types.ts';

// Match RideModel.swift and TimeEstimate.swift for tracks without a surface map.
// Each bike has a drag area (m²) and rolling resistance on asphalt.
const bikes = {
  road: [0.32, 0.005],
  gravel: [0.38, 0.007],
  loaded: [0.5, 0.008],
  mountain: [0.48, 0.012]
};

function speedOnSlope(slope: number, hours: number, settings: RideSettings) {
  const [area, rolling] = bikes[settings.bike ?? 'gravel'];
  const drag = 0.5 * 1.2 * area;
  const resistance = ((settings.mass ?? 90) * 9.81 * (slope + rolling)) / Math.sqrt(1 + slope * slope);
  const remaining = Math.max(0.6, 1 - ((settings.fatigue ?? 1) / 100) * hours);
  const power = (settings.power ?? 150) * remaining * 0.97;

  // Solve the power balance in m/s. Cap descents before applying the rider's offset.
  let lo = 0;
  let hi = 40;
  for (let i = 0; i < 40; i++) {
    const v = (lo + hi) / 2;
    if (drag * v * v * v + resistance * v < power) lo = v;
    else hi = v;
  }
  if (slope < 0) {
    const limit = ((settings.maxSpeed ?? 45) / 3.6) * (slope < -0.08 ? 0.7 : 1);
    lo = Math.min(lo, limit);
  }
  return Math.max(1, lo + (settings.offset ?? 0) / 3.6);
}

// Build once per file. Interpolate sparse elevations at the same equally spaced
// boundaries as GPXLoader.gradeSegments, then interpolate time within each stretch.
export function cyclingEstimate(ride: Ride) {
  const settings = ride.settings ?? {};
  if (settings.sport && settings.sport !== 'cycling') return null;
  const profile = ride.points.filter(
    (point): point is TrackPoint & { elevation: number } => point.elevation !== null
  );
  if (profile.length < 2 || ride.totalDistance <= 0) return null;
  const count = Math.max(1, Math.min(20000, Math.floor(ride.totalDistance / 100)));
  const step = ride.totalDistance / count;
  let index = 0;
  function elevation(distance: number) {
    while (index < profile.length - 2 && profile[index + 1].distance < distance) index++;
    const a = profile[index];
    const b = profile[index + 1];
    if (b.distance <= a.distance) return a.elevation;
    const t = Math.max(0, Math.min(1, (distance - a.distance) / (b.distance - a.distance)));
    return a.elevation + (b.elevation - a.elevation) * t;
  }

  const seconds = new Float64Array(count + 1);
  let previous = elevation(0);
  for (let i = 0; i < count; i++) {
    const height = elevation((i + 1) * step);
    const speed = speedOnSlope((height - previous) / step, seconds[i] / 3600, settings);
    seconds[i + 1] = seconds[i] + step / speed;
    previous = height;
  }

  return {
    pauseFactor: 1 + (settings.pauseMinutes ?? 0) / 60,
    movingAt(distance: number) {
      const position = Math.max(0, Math.min(count, distance / step));
      const i = Math.min(count - 1, Math.floor(position));
      return seconds[i] + (seconds[i + 1] - seconds[i]) * (position - i);
    }
  };
}
