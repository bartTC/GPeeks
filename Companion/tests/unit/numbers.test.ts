import { expect, test } from 'vitest';
import { imperial, metric } from '../../src/lib/numbers.ts';

test('route distances switch from feet to miles and lose decimals at 100 miles', () => {
  const mile = 1609.344;
  expect(imperial.distanceText(30.48)).toBe('100 ft');
  expect(imperial.distanceText(mile)).toBe(imperial.distance(mile) + ' mi');
  expect(imperial.dashboard(99 * mile)).toBe(imperial.distance(99 * mile));
  expect(imperial.dashboard(100 * mile)).toBe('100');
  expect(imperial.fromStart(0)).toBe('0 mi');
  expect(metric.fromStart(0)).toBe('0 km');
  expect(metric.distanceText(500)).toBe('500 m');
  expect(metric.distanceText(999)).toBe('999 m');
  expect(metric.distanceText(1000)).toBe(metric.distance(1000) + ' km');
});

test('every speed survives an unchanged picker and every mph setting round trips', () => {
  for (let tenths = 1; tenths <= 999; tenths++) {
    const speed = tenths / 10;
    expect(imperial.speedKmh(imperial.speedTenths(speed), speed)).toBe(speed);
    expect(metric.speedKmh(tenths, null)).toBe(speed);
  }
  for (let tenths = 1; tenths <= 621; tenths++) {
    const speed = imperial.speedKmh(tenths, null);
    expect(speed).toBeLessThanOrEqual(99.9);
    expect(imperial.speedTenths(speed)).toBe(tenths);
  }
});

test('running pace uses whole seconds and keeps the original unrounded average', () => {
  expect(metric.speedText(10, 'running')).toBe('6:00 min/km');
  expect(imperial.speedText(10, 'running')).toBe('9:39 min/mi');
  expect(imperial.paceKmh(579, 10)).toBe(10);
  expect(metric.paceKmh(361, 10)).toBe(3600 / 361);
  expect(imperial.paceKmh(600, null)).toBeCloseTo(9.656064, 8);
  expect(metric.paceKmh(0, null)).toBe(0);
  expect(metric.paceKmh(36, null)).toBe(0);
});
