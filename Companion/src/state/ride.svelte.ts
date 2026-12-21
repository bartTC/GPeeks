import type { SavedRide } from '../lib/storage.ts';
import { demoRide } from '#ride-runtime';
import { loadRide, replaceRide, updateRide } from '../lib/storage.ts';
import { readGPX } from '../lib/gpx.ts';
import { RideSession } from '../lib/forecast.ts';
import { setActiveRide } from './location.svelte.ts';

class ActiveRide {
  // A new session replaces the whole GPX. Never proxy its thousands of points.
  currentSession = $state.raw<RideSession | null>(null);
  get currentRide() {
    return this.currentSession?.ride ?? null;
  }

  visibleWaypoints = $derived(this.currentRide?.waypoints.filter((p) => !p.hidden) ?? []);

  message = $state('');
  saved = $state(false);
  private timer?: number;

  notice(message: string, saved = false) {
    clearTimeout(this.timer);
    this.message = message;
    this.saved = saved;
    if (saved) this.timer = window.setTimeout(() => this.notice(''), 3500);
  }
}

export const ride = new ActiveRide();

let activeId: string | null;

export function canReload() {
  return !ride.currentRide || !!activeId || confirm('This ride is not saved. Reload and lose this copy?');
}

async function checkOffline(id: string) {
  // Both APIs are optional. A denied persistence request cannot undo a
  // completed IndexedDB transaction or turn an import into a file error.
  try {
    await navigator.storage?.persist?.();
  } catch {
    /* Best effort. */
  }
  if (import.meta.env.DEV || !navigator.serviceWorker) return;
  const registration = await navigator.serviceWorker.ready;
  if (activeId === id && registration.scope === new URL('.', document.baseURI).href) {
    registration.active?.postMessage({ type: 'check-offline', id });
  }
}

function activate(session: RideSession, id: string | null, saved?: SavedRide, sample = false) {
  ride.currentSession = session;
  activeId = id;
  ride.notice('');
  async function save(changes: SavedRide) {
    if (__DEMO__ || !id || id !== activeId) return;
    try {
      if (!(await updateRide(id, changes)) && id === activeId) {
        activeId = null;
        ride.notice('This ride was replaced in another window. Changes here will not be saved.');
      }
    } catch {
      if (id === activeId) ride.notice('Could not save your latest progress. Check device storage.');
    }
  }
  if (__DEMO__) demoRide!.load(session, sample, () => setActiveRide(session, undefined, save));
  else setActiveRide(session, saved, save);
}

async function restore() {
  try {
    const { file, session } = await loadRide();
    if (!file) return;
    if (!file.id || !file.name || !(file.bytes instanceof ArrayBuffer)) throw new Error('Invalid copy');
    const parsed = await readGPX(new File([file.bytes], file.name));
    if (!parsed?.hasLine) throw new Error('Incomplete GPX');
    const restored = new RideSession(parsed);
    const saved = session?.id === file.id ? session : null;
    if (saved?.speed) {
      try {
        restored.applySpeed(saved.speed.speed, saved.speed);
      } catch {
        /* A bad speed must not hide a valid GPX. */
      }
    }
    activate(restored, file.id, saved ?? {});
  } catch {
    ride.notice('Could not load a saved ride. Use Open GPX to choose a file.');
  }
}

export async function startup() {
  if (__DEMO__) {
    if (!demoRide) throw new Error('Missing simulator runtime');
    const sample = await readGPX(demoRide.file);
    if (!sample) throw new Error('Missing sample ride');
    activate(new RideSession(sample), null, undefined, true);
    return;
  }
  navigator.serviceWorker?.addEventListener('message', ({ data }) => {
    if (data?.type === 'offline-status' && data.id === activeId && data.ready && !ride.message) {
      ride.notice('✓ Route available offline', true);
    }
  });
  await restore();
}

export async function openFile(file: File, showError: (message: string) => void) {
  try {
    const bytes = await file.arrayBuffer();
    const parsed = await readGPX(new File([bytes], file.name));
    if (!parsed?.hasLine) {
      showError('Choose a GPX file with at least two valid points in one track segment or route.');
      return;
    }
    const session = new RideSession(parsed);
    if (__DEMO__) return activate(session, null);
    let id;
    try {
      id = await replaceRide(file.name, bytes);
    } catch {
      if (activeId) {
        showError('Could not save the new ride. Check device storage. Your previous ride is unchanged.');
        return;
      }
      activate(session, null);
      ride.notice('Storage unavailable. This ride is open in this window only.');
      return;
    }
    activate(session, id);
    checkOffline(id).catch(() => {
      if (id === activeId) ride.notice('Ride saved. Could not verify offline availability.');
    });
  } catch {
    showError('Could not read the file. Check that it is downloaded to your device and try again.');
  }
}
