import { demoRide } from '#ride-runtime';
import { setupUpdates, shouldReload, reloadLatest } from './updates.js';
import Alpine from 'alpinejs';
import 'htmx.org';
import { loadRide, replaceRide, updateRide } from './storage.js';
import { readGPX } from './gpx.js';
import { RideSession } from './forecast.js';
import { showRide, setupAppearance } from './dashboard.js';
import { setActiveRide } from './location.js';

export let currentRide = null;
export let currentSession = null;

const find = selector => document.querySelector(selector);
const error = find('#error');
setupAppearance();

const landscape = matchMedia('(orientation: landscape) and (pointer: coarse)');
const portrait = document.getElementById('portrait');
function checkOrientation() {
  if (landscape.matches) portrait.showModal();
  else portrait.close();
}
portrait.oncancel = event => event.preventDefault();
landscape.addEventListener('change', checkOrientation);
checkOrientation();

function showError(message) {
  find('#message').textContent = message;
  if (portrait.open) portrait.close();
  error.showModal();
  checkOrientation();
}

const storage = find('#storage');
let activeId;
let noticeTimer;

function notice(message, saved = false) {
  clearTimeout(noticeTimer);
  storage.hidden = !message;
  storage.toggleAttribute('data-saved', saved);
  storage.textContent = message;
  if (saved) noticeTimer = setTimeout(() => { storage.hidden = true; }, 3500);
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
  currentSession = session;
  currentRide = session.ride;
  activeId = id;
  notice('');
  async function save(changes) {
    if (__DEMO__ || !id || id !== activeId) return;
    try {
      if (!await updateRide(id, changes) && id === activeId) {
        activeId = null;
        notice('This ride was replaced in another window. Changes here will not be saved.');
      }
    } catch {
      if (id === activeId) notice('Could not save your latest progress. Check device storage.');
    }
  }
  if (__DEMO__) demoRide.load(session, sample, () => setActiveRide(session, undefined, save));
  else setActiveRide(session, saved, save);
  showRide(session);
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
    notice('Could not load a saved ride. Use Open GPX to choose a file.');
  }
}

async function openDemo() {
  find('.welcome').hidden = true;
  find('#ride-location').hidden = true;
  const status = find('#release');
  status.classList.add('demo');
  status.textContent = 'Simulator · Open timeline to play';
  const ride = await readGPX(demoRide.file);
  activate(new RideSession(ride), null, undefined, true);
}

// Serialise startup and file selection so a slow local read cannot win a race
// against the rider opening a new file.
const startup = __DEMO__ ? openDemo() : restore();
Alpine.data('companion', () => ({
  opening: false,
  updating: false,
  async reloadApp(event) {
    if (__DEMO__ || this.opening || this.updating || !shouldReload(event)) return;
    if (currentRide && !activeId && !confirm('This ride is not saved. Reload and lose this copy?')) return;
    this.updating = true;
    await reloadLatest();
    this.updating = false;
  },
  async openFile(picker) {
    const file = picker.files[0];
    if (!file || this.opening || this.updating) return;
    picker.value = '';
    this.opening = true;
    try {
      await startup;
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
        notice('Storage unavailable. This ride is open in this window only.');
        return;
      }
      activate(session, id);
      checkOffline(id).catch(() => {
        if (id === activeId) notice('Ride saved. Could not verify offline availability.');
      });
    } catch {
      showError('Could not read the file. Check that it is downloaded to your device and try again.');
    } finally {
      this.opening = false;
    }
  }
}));
Alpine.start();

if (!__DEMO__ && import.meta.env.PROD && 'serviceWorker' in navigator) {
  navigator.serviceWorker.addEventListener('message', ({ data }) => {
    if (data?.type === 'offline-status' && data.id === activeId && data.ready && storage.hidden) {
      notice('✓ Route available offline', true);
    }
  });
}
if (!__DEMO__) setupUpdates();
