import { demoRide } from '#ride-runtime';
import { loadRide, replaceRide, updateRide } from './storage.js';
import { readGPX } from './gpx.js';
import { RideSession } from './forecast.js';
import { setActiveRide } from './location.js';
import { ride as ui } from './ride.svelte.ts';

let activeId;

export function canReload() {
  return !ui.currentRide || !!activeId || confirm('This ride is not saved. Reload and lose this copy?');
}

async function checkOffline(id) {
  // Both APIs are optional. A denied persistence request cannot undo a
  // completed IndexedDB transaction or turn an import into a file error.
  try { await navigator.storage?.persist?.(); } catch { /* Best effort. */ }
  if (import.meta.env.DEV || !navigator.serviceWorker) return;
  const registration = await navigator.serviceWorker.ready;
  if (activeId === id && registration.scope === new URL('.', document.baseURI).href) {
    registration.active?.postMessage({ type: 'check-offline', id });
  }
}

function activate(session, id, saved, sample = false) {
  ui.currentSession = session;
  activeId = id;
  ui.notice('');
  async function save(changes) {
    if (__DEMO__ || !id || id !== activeId) return;
    try {
      if (!await updateRide(id, changes) && id === activeId) {
        activeId = null;
        ui.notice('This ride was replaced in another window. Changes here will not be saved.');
      }
    } catch {
      if (id === activeId) ui.notice('Could not save your latest progress. Check device storage.');
    }
  }
  if (__DEMO__) demoRide.load(session, sample, () => setActiveRide(session, undefined, save));
  else setActiveRide(session, saved, save);
}

async function restore() {
  try {
    const { file, session } = await loadRide();
    if (!file) return;
    if (!file.id || !file.name || !(file.bytes instanceof ArrayBuffer)) throw new Error('Invalid copy');
    const ride = await readGPX(new File([file.bytes], file.name));
    if (!ride?.hasLine) throw new Error('Incomplete GPX');
    const restored = new RideSession(ride);
    const saved = session?.id === file.id ? session : null;
    if (saved?.speed) {
      try { restored.applySpeed(saved.speed.speed, saved.speed); }
      catch { /* A bad speed must not hide a valid GPX. */ }
    }
    activate(restored, file.id, saved ?? {});
  } catch {
    ui.notice('Could not load a saved ride. Use Open GPX to choose a file.');
  }
}

export async function startup() {
  if (__DEMO__) {
    const sample = await readGPX(demoRide.file);
    activate(new RideSession(sample), null, undefined, true);
    return;
  }
  navigator.serviceWorker?.addEventListener('message', ({ data }) => {
    if (data?.type === 'offline-status' && data.id === activeId && data.ready && !ui.message) {
      ui.notice('✓ Route available offline', true);
    }
  });
  await restore();
}

export async function openFile(file, showError) {
  try {
    const bytes = await file.arrayBuffer();
    const ride = await readGPX(new File([bytes], file.name));
    if (!ride?.hasLine) {
      showError('Choose a GPX file with at least two valid points in one track segment or route.');
      return;
    }
    const session = new RideSession(ride);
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
      ui.notice('Storage unavailable. This ride is open in this window only.');
      return;
    }
    activate(session, id);
    checkOffline(id).catch(() => {
      if (id === activeId) ui.notice('Ride saved. Could not verify offline availability.');
    });
  } catch {
    showError('Could not read the file. Check that it is downloaded to your device and try again.');
  }
}
