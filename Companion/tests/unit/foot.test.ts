import { expect, test } from 'vitest';
import { footSpeed } from '../../src/lib/foot.ts';
import { RideSession } from '../../src/lib/forecast.ts';
import type { Ride, RideSettings } from '../../src/lib/types.ts';

// 100 m level, then 100 m gaining 20 m. As in TimeEstimateTests.swift,
// the ascent limit is tighter than the gradient rule on that climb.
function plan(settings: RideSettings) {
  return new RideSession({
    points: [
      { distance: 0, elevation: 0 },
      { distance: 100, elevation: 0 },
      { distance: 200, elevation: 20 }
    ],
    totalDistance: 200,
    waypoints: [] as Ride['waypoints'],
    settings: { fatigue: 0, ...settings }
  } as Ride);
}

test('hiking uses the ascent limit, then adds hourly pauses once', () => {
  const session = plan({
    sport: 'hiking',
    flatSpeed: 5,
    climbRate: 300,
    pauseMinutes: 10
  });
  expect(session.estimate?.movingAt(100)).toBeCloseTo(72, 8);
  expect(session.estimate?.movingAt(150)).toBeCloseTo(192, 8);
  expect(session.previewPlan()?.finish.elapsed).toBeCloseTo(364, 8);
  expect(session.previewPlan(1)?.finish.elapsed).toBeCloseTo(840, 8);
});

test('running uses its own defaults and preserves the terrain after a correction', () => {
  const session = plan({ sport: 'running' });
  expect(session.estimate?.movingAt(100)).toBeCloseTo(36, 8);
  expect(session.estimate?.movingAt(200)).toBeCloseTo(156, 8);
  expect(session.previewPlan(3600 / 367)?.finish.elapsed).toBeCloseTo(73.4, 8);
});

test('the Mac gradient curve peaks at −5%, then falls back to flat speed at −10%', () => {
  const settings = { sport: 'hiking', flatSpeed: 5 };
  expect(footSpeed(-0.05, 0, settings) * 3.6).toBeCloseTo(5.956, 3);
  expect(footSpeed(-0.1, 0, settings) * 3.6).toBeCloseTo(5, 8);
  expect(footSpeed(0.08, 0, { ...settings, climbRate: 500 }) * 3.6).toBeCloseTo(
    3.779,
    3
  );
});

test('fatigue limits both speeds to 60% before offset and minimum', () => {
  const settings = { sport: 'hiking', fatigue: 10, flatSpeed: 5, offset: 1 };
  expect(footSpeed(0, 5, settings) * 3.6).toBeCloseTo(4, 8);
  expect(footSpeed(0.2, 5, settings) * 3.6).toBeCloseTo(1.9, 8);
  expect(footSpeed(0.2, 5, { ...settings, offset: -1 })).toBe(0.25);
});
