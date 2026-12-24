import { expect, test } from 'vitest';
import { speedOnSlope, type Balance } from '../../src/lib/cycling.ts';
import { timeEstimate, type Stretch } from '../../src/lib/estimate.ts';
import type { Ride, RideSettings } from '../../src/lib/types.ts';

const settings: RideSettings = {
  bike: 'road',
  mass: 90,
  power: 150,
  fatigue: 2,
  maxSpeed: 45
};
const ride = {
  settings,
  totalDistance: 250,
  points: [
    { distance: 0, elevation: 0 },
    { distance: 250, elevation: 10 }
  ]
} as Ride;

test('a trace follows the same equal stretches and power balance as the estimate', () => {
  const rows: (Stretch & Balance)[] = [];
  const estimate = timeEstimate(ride, {
    trace: (s) => {
      if ('watts' in s) rows.push(s);
    }
  })!;
  expect(rows).toHaveLength(2);
  expect(rows[0]).toMatchObject({
    from: 0,
    to: 125,
    height: 0,
    slope: 0.04,
    watts: 150,
    wheel: 145.5,
    braking: 0
  });
  expect(rows[1].height).toBe(5);
  expect(rows[1].watts).toBeCloseTo(150 - (3 * rows[0].seconds) / 3600, 9);
  expect(rows[0].gravity + rows[0].rolling + rows[0].air).toBeCloseTo(145.5, 6);
  expect(estimate.movingAt(250)).toBeCloseTo(
    rows[0].seconds + rows[1].seconds,
    9
  );
  expect(estimate.movingAt(250)).toBe(timeEstimate(ride)!.movingAt(250));
});
test('descent threshold, fatigue floor, offset and minimum speed are applied in order', () => {
  expect(speedOnSlope(-0.08, 21, { ...settings, offset: 2 }) * 3.6).toBeCloseTo(
    47
  );
  expect(
    speedOnSlope(-0.081, 21, { ...settings, offset: 2 }) * 3.6
  ).toBeCloseTo(33.5);
  expect(speedOnSlope(0, 20, settings)).toBe(speedOnSlope(0, 35, settings));
  expect(speedOnSlope(0, 0, { ...settings, offset: -50 })).toBe(1);
  expect(speedOnSlope(0, 0, settings, { area: 0.5 })).toBeLessThan(
    speedOnSlope(0, 0, settings)
  );
});
