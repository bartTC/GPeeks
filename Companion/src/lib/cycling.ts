/**
 * The cycling time estimate: how long the bike model takes for each stretch
 * of the track.
 *
 * The model and its numbers match RideModel.swift and TimeEstimate.swift.
 * Unknown ground has the same rolling resistance as asphalt.
 */
import type { RideSettings } from './types.ts';
import type { Surface } from './surface.ts';

const resistanceFactor = {
  asphalt: 1,
  unknown: 1,
  compacted: 1.3,
  gravel: 1.7,
  cobbles: 1.8,
  dirt: 2.5
};

/** What the estimate takes for a setting that is missing in the file. */
export const defaults = {
  fatigue: 1,
  maxSpeed: 45,
  offset: 0,
  pauseMinutes: 0
};

// Each bike has a drag area (m²) and rolling resistance on asphalt.
export const bikes = {
  road: [0.32, 0.005],
  gravel: [0.38, 0.007],
  loaded: [0.5, 0.008],
  mountain: [0.48, 0.012]
};

// Only the website's experiments supply overrides. None are saved in a ride.
export interface Physics {
  area?: number;
  crr?: number;
  density?: number;
  efficiency?: number;
  steepLimit?: number;
  minimum?: number;
}

/** Power balance at the capped speed, before the empirical offset and minimum. */
export interface Balance {
  watts: number;
  wheel: number;
  gravity: number;
  rolling: number;
  air: number;
  braking: number;
  equilibrium: number;
  capped: number;
  atMinimum: boolean;
  atFloor: boolean;
}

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
export function speedOnSlope(
  slope: number,
  hours: number,
  settings: RideSettings,
  physics?: Physics,
  inspect?: (balance: Balance) => void,
  ground: Surface = 'unknown'
) {
  const bike = bikes[settings.bike!];
  const area = physics?.area ?? bike[0];
  const rolling = (physics?.crr ?? bike[1]) * resistanceFactor[ground];
  const drag = 0.5 * (physics?.density ?? 1.2) * area;
  const resistance =
    (settings.mass! * 9.81 * (slope + rolling)) / Math.sqrt(1 + slope * slope);
  const remaining = Math.max(
    0.6,
    1 - ((settings.fatigue ?? defaults.fatigue) / 100) * hours
  );
  const watts = settings.power! * remaining;
  const power = watts * (physics?.efficiency ?? 0.97);

  // Solve the power balance in m/s. Cap descents before applying the rider's offset.
  let lo = 0;
  let hi = 40;
  for (let i = 0; i < 40; i++) {
    const v = (lo + hi) / 2;
    if (drag * v * v * v + resistance * v < power) lo = v;
    else hi = v;
  }
  const equilibrium = lo;
  if (slope < 0) {
    const limit =
      ((settings.maxSpeed ?? defaults.maxSpeed) / 3.6) *
      (slope < -0.08 ? (physics?.steepLimit ?? 0.7) : 1);
    lo = Math.min(lo, limit);
  }
  const corrected = lo + (settings.offset ?? defaults.offset) / 3.6;
  const minimum = physics?.minimum ?? 1;
  if (inspect) {
    const factor = (settings.mass! * 9.81 * lo) / Math.sqrt(1 + slope * slope);
    const air = drag * lo ** 3;
    inspect({
      watts,
      wheel: power,
      gravity: factor * slope,
      rolling: factor * rolling,
      air,
      braking:
        lo < equilibrium ? Math.max(0, power - air - resistance * lo) : 0,
      equilibrium,
      capped: lo,
      atMinimum: corrected <= minimum,
      atFloor: remaining === 0.6
    });
  }
  return Math.max(minimum, corrected);
}
