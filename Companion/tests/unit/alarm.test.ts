import { expect, test, vi } from 'vitest';
import { nextAlarm } from '../../src/lib/alarm.ts';

test('the missing hour in Berlin cannot silently move an alarm to 03:30', () => {
  vi.stubEnv('TZ', 'Europe/Berlin');
  try {
    const now = new Date('2027-03-28T01:30:00+01:00');
    expect(nextAlarm(now, 2, 30)).toBeNull();
    expect(nextAlarm(now, 3, 0)).toEqual(new Date('2027-03-28T03:00:00+02:00'));
  } finally {
    vi.unstubAllEnvs();
  }
});
