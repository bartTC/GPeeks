// Assertions the app tests share beside Playwright's expect.
import { expect } from '@playwright/test';

/**
 * Checks that two numbers are close: within `delta` when given, else equal
 * after rounding their difference to `places` decimals (seven by default),
 * the same rule as Python's assertAlmostEqual the tests were written with.
 */
export function expectClose(
  actual: number,
  expected: number,
  { delta, places = 7 }: { delta?: number; places?: number } = {}
) {
  if (delta !== undefined) {
    expect(
      Math.abs(actual - expected),
      `${actual} is not within ${delta} of ${expected}`
    ).toBeLessThanOrEqual(delta);
  } else {
    const factor = 10 ** places;
    expect(
      Math.round((actual - expected) * factor) / factor,
      `${actual} is not ${expected} to ${places} places`
    ).toBe(0);
  }
}

/**
 * Replaces every undefined in a value from the page with null, keeping the
 * keys. Playwright hands Python None for both, and the tests compare with
 * null; in JavaScript the two stay apart, so a page value goes through this
 * before it is compared with null.
 */
export function nulls<T>(value: T): T {
  if (value === undefined) return null as T;
  if (Array.isArray(value)) return value.map(nulls) as T;
  if (
    value &&
    typeof value === 'object' &&
    Object.getPrototypeOf(value) === Object.prototype
  ) {
    return Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, nulls(item)])
    ) as T;
  }
  return value;
}
