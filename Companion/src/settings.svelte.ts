import { preferences } from '#ride-runtime';
import { defaultLimits } from './position.js';

export const key = 'gpeeks-companion:distances';
export const choices = {
  trackLimitMeters: [100, 250, 500],
  arrivalRadiusMeters: [50, 100, 250, 500],
  breakRadiusMeters: [50, 100, 250, 500],
  departureBufferMeters: [25, 50, 100, 250],
  maxAccuracy: [25, 50, 100]
};

export function readLimits() {
  const limits = { ...defaultLimits };
  try {
    if (!preferences) return limits;
    const saved = JSON.parse(preferences.getItem(key) ?? 'null');
    for (const [name, options] of Object.entries(choices)) {
      if (options.includes(saved?.[name])) limits[name as keyof typeof limits] = saved[name];
    }
  } catch {
    /* Settings also work in memory. */
  }
  return limits;
}

export const settings = $state({ guide: false, shortcutReady: false, limits: readLimits(), alarmMinutes: 20 });

export function storeLimits(next: typeof defaultLimits) {
  settings.limits = next;
  try {
    preferences?.setItem(key, JSON.stringify(next));
  } catch {
    /* Memory only. */
  }
}

export const gpsUI = $state({
  state: 'unknown',
  label: 'Checking location access…',
  title: 'Location access',
  info: '',
  showHelp: false,
  hideRequest: false,
  request: 'Allow location',
  accuracy: '',
  position: null as { status: string; text: string } | null,
  notice: null as { state: string; title: string; hint: string; label?: string } | null
});
