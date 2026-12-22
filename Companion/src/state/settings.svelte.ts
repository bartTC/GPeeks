/**
 * The settings more than one view needs: the GPS distances, the default alarm
 * duration and the state of the alarm shortcut guide. The distances are saved
 * in local storage and also work in memory.
 */
import { preferences } from '#ride-runtime';
import { defaultLimits } from '../lib/position.ts';

/** The storage key of the distances; Settings follows changes to it made in another window. */
export const key = 'gpeeks-companion:distances';
/** The values Settings offers for each distance, in metres. */
export const choices = {
  trackLimitMeters: [100, 250, 500],
  arrivalRadiusMeters: [50, 100, 250, 500],
  breakRadiusMeters: [50, 100, 250, 500],
  departureBufferMeters: [25, 50, 100, 250],
  maxAccuracy: [25, 50, 100]
};

/** The saved distances; each that is not one of the offered values falls back to its default. */
export function readLimits() {
  const limits = { ...defaultLimits };
  try {
    if (!preferences) return limits;
    const saved = JSON.parse(preferences.getItem(key) ?? 'null');
    for (const [name, options] of Object.entries(choices)) {
      if (options.includes(saved?.[name]))
        limits[name as keyof typeof limits] = saved[name];
    }
  } catch {
    /* Settings also work in memory. */
  }
  return limits;
}

/**
 * `guide` is true while the alarm shortcut guide is shown, `shortcutReady`
 * once the rider has marked the shortcut as working, and `alarmMinutes` is
 * the default alarm duration.
 */
export const settings = $state({
  guide: false,
  shortcutReady: false,
  limits: readLimits(),
  alarmMinutes: 20
});

/** Sets new distances and saves them. */
export function storeLimits(next: typeof defaultLimits) {
  settings.limits = next;
  try {
    preferences?.setItem(key, JSON.stringify(next));
  } catch {
    /* Memory only. */
  }
}
