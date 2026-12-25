/**
 * Settings shared across views: maps, units, GPS distances, the default alarm
 * duration and the state of the alarm shortcut guide. The distances are saved
 * in local storage and also work in memory.
 */
import { preferences } from '#ride-runtime';
import { metric, imperial, type DisplayUnits } from '../lib/numbers.ts';
import { defaultLimits } from '../lib/position.ts';

// A missing, inaccessible or unrecognised value never enables external maps.
// Simulators have no preferences store and keep the choice in memory only.
export const appleMapsKey = 'gpeeks-companion:apple-maps';
/** Only an explicit saved opt-in enables the Apple basemap on startup. */
export function readAppleMaps() {
  try {
    return preferences?.getItem(appleMapsKey) === 'enabled';
  } catch {
    return false;
  }
}
/** Apply changes immediately, including when storage is unavailable. */
export function storeAppleMaps(enabled: boolean) {
  settings.appleMaps = enabled;
  try {
    if (enabled) preferences?.setItem(appleMapsKey, 'enabled');
    else preferences?.removeItem(appleMapsKey);
  } catch {
    // The current session still honours the choice.
  }
}

const unitKey = 'gpeeks-companion:units';

function readUnits() {
  try {
    if (preferences?.getItem(unitKey) === 'imperial') return imperial;
  } catch {
    /* Use the metric default. */
  }
  return metric;
}

/** Apply the display units immediately and remember them when storage is available. */
export function storeUnits(units: DisplayUnits) {
  settings.units = units;
  try {
    preferences?.setItem(unitKey, units.imperial ? 'imperial' : 'metric');
  } catch {
    /* Memory only. */
  }
}

/** The storage key of the distances; Settings follows changes to it made in another window. */
export const key = 'gpeeks-companion:distances';
/** The values Settings offers for each distance, in metres. */
export const choices = {
  trackLimitMeters: [100, 250, 500],
  arrivalRadiusMeters: [50, 100, 250, 500],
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
  appleMaps: readAppleMaps(),
  shortcutReady: false,
  units: readUnits(),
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
