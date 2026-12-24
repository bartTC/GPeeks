import { expect, test } from 'vitest';
import { remainingMinutes } from '../../src/lib/forecast.ts';

test.each([
  {
    name: 'a fractional allowance and a partial break',
    // 4 min 24 s moving, 26.4 s allowance, 15 minutes planned and 24 s still to wait.
    finish: { moving: 264, elapsed: 1214.4 },
    factor: 1.1,
    expected: { moving: 4, allowance: 1, breaks: 15, total: 20 }
  },
  {
    name: 'a fixed speed without an estimate',
    // 59 min 40 s moving, 40 seconds left to wait.
    finish: { moving: 3580, elapsed: 3620 },
    factor: undefined,
    expected: { moving: 60, allowance: 0, breaks: 0, total: 60 }
  },
  {
    name: 'a half-minute allowance',
    finish: { moving: 300, elapsed: 330 },
    factor: 1.1,
    expected: { moving: 5, allowance: 1, breaks: 0, total: 6 }
  }
])('rounded subtotals add up with $name', ({ finish, factor, expected }) => {
  expect(remainingMinutes(finish, factor)).toEqual(expected);
});
