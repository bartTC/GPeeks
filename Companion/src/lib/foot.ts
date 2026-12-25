/** Hiking and running on the saved surface, as in RideModel.swift
 * (FootModel) and TimeEstimate.swift. Gradients are rise over run.
 */
import type { RideSettings } from './types.ts';
import type { Surface } from './surface.ts';

const speedFactor = {
  asphalt: 1,
  unknown: 1,
  compacted: 1,
  gravel: 0.95,
  cobbles: 1,
  dirt: 0.9
};

const running = { flatSpeed: 10, climbRate: 600 } as const;
const hiking = { flatSpeed: 4.5, climbRate: 300 } as const;

/** Use the Mac's initial values if a route on foot omits either setting. */
export function footDefaults(sport?: string) {
  return sport === 'running' ? running : hiking;
}

/** Only an explicit sport in the file selects a model on foot. */
export function onFoot(sport?: string) {
  return sport === 'hiking' || sport === 'running';
}

/** Initial moving average in km/h for the wheels and standalone simulator. */
export function defaultSpeed(sport?: string) {
  return onFoot(sport) ? footDefaults(sport).flatSpeed : 25;
}

/** Speeds in m/s before and after the ascent limit, for the website's profile. */
export interface FootBalance {
  sport: string;
  share: number;
  gradientFactor: number;
  equilibrium: number;
  capped: number;
  atMinimum: boolean;
  atFloor: boolean;
}

/** Slowest walking speed in m/s, after the route correction. */
export const minimumFootSpeed = 0.25;

/** Speed in m/s. Fatigue reduces both the flat speed and maximum ascent. */
export function footSpeed(
  slope: number,
  hours: number,
  settings: RideSettings,
  inspect?: (step: FootBalance) => void,
  ground: Surface = 'unknown'
) {
  const sport = settings.sport ?? 'hiking';
  const base = footDefaults(sport);
  const share = Math.max(0.6, 1 - ((settings.fatigue ?? 1) / 100) * hours);
  const gradientFactor =
    Math.exp(-3.5 * Math.abs(slope + 0.05)) / Math.exp(-3.5 * 0.05);
  const equilibrium =
    ((settings.flatSpeed ?? base.flatSpeed) / 3.6) *
    share *
    gradientFactor *
    speedFactor[ground];
  const capped =
    slope > 0
      ? Math.min(
          equilibrium,
          (((settings.climbRate ?? base.climbRate) / 3600) * share) / slope
        )
      : equilibrium;
  const corrected = capped + (settings.offset ?? 0) / 3.6;
  inspect?.({
    sport,
    share,
    gradientFactor,
    equilibrium,
    capped,
    atMinimum: corrected <= minimumFootSpeed,
    atFloor: share === 0.6
  });
  return Math.max(minimumFootSpeed, corrected);
}
