import { loadRide, replaceRide, updateRide } from './storage.js';
import { readGPX } from './gpx.js';
import { RideSession } from './forecast.js';
import { openMap } from './map.js';
import { setActiveRide } from './location.js';

export let currentRide = null;
export let currentSession = null;

const find = selector => document.querySelector(selector);
const picker = find('#file');
const openButton = find('#open');
const error = find('#error');
const route = find('#route');

const landscape = matchMedia('(orientation: landscape) and (pointer: coarse)');
const portrait = document.getElementById('portrait');
function checkOrientation() {
  if (landscape.matches) portrait.showModal();
  else portrait.close();
}
portrait.oncancel = event => event.preventDefault();
landscape.addEventListener('change', checkOrientation);
checkOrientation();

for (const button of document.querySelectorAll('[data-close]')) {
  button.onclick = () => button.closest('dialog').close();
}

function showError(message) {
  find('#message').textContent = message;
  if (portrait.open) portrait.close();
  error.showModal();
  checkOrientation();
}

find('#map-open').onclick = () => openMap(currentSession);
openButton.onclick = () => picker.click();
find('#retry').onclick = () => {
  error.close();
  picker.click();
};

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
  if (!navigator.serviceWorker) return;
  const registration = await navigator.serviceWorker.ready;
  if (activeId === id && registration.scope === new URL('.', import.meta.url).href) {
    registration.active?.postMessage({ type: 'check-offline', id });
  }
}

function activate(session, id, saved) {
  currentSession = session;
  currentRide = session.ride;
  activeId = id;
  notice('');
  async function save(changes) {
    if (!id || id !== activeId) return;
    try {
      if (!await updateRide(id, changes) && id === activeId) {
        activeId = null;
        notice('This ride was replaced in another window. Changes here will not be saved.');
      }
    } catch {
      if (id === activeId) notice('Could not save your latest progress. Check device storage.');
    }
  }
  session.onSpeedChange = speed => save({ speed });
  setActiveRide(session, saved, save);
  const { filename, points, kind, waypoints } = currentRide;
  route.querySelector('strong').textContent = filename;
  route.querySelector('span').textContent =
    points.length.toLocaleString('en') + ' ' + kind + ' points · ' + waypoints.length +
    (waypoints.length === 1 ? ' waypoint' : ' waypoints');
  route.hidden = false;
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
    activate(restored, file.id, saved);
  } catch {
    notice('Could not load a saved ride. Use Open GPX to choose a file.');
  }
}

// Serialise startup and file selection so a slow local read cannot win a race
// against the rider opening a new file.
const startup = restore();
picker.onchange = async () => {
  const file = picker.files[0];
  if (!file || openButton.disabled) return;
  picker.value = '';
  openButton.disabled = true;
  find('#open span').textContent = 'Opening…';
  try {
    await startup;
    const bytes = await file.arrayBuffer();
    const ride = await readGPX(new File([bytes], file.name));
    if (!ride?.hasLine) {
      showError('Choose a GPX file with at least two valid points in one track segment or route.');
      return;
    }
    const session = new RideSession(ride);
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
    openButton.disabled = false;
    find('#open span').textContent = 'Open GPX';
  }
};

// A pending worker activates once the previous version is no longer in use.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.addEventListener('message', ({ data }) => {
    if (data?.type === 'offline-status' && data.id === activeId && data.ready && storage.hidden) {
      notice('✓ Route available offline', true);
    }
  });
  async function checkForUpdates() {
    try {
      const registration = await navigator.serviceWorker.register('./sw.js', { updateViaCache: 'none' });
      if (registration.active) await registration.update();
    } catch (error) {
      if (navigator.onLine) console.warn('Companion update unavailable', error);
    }
  }
  checkForUpdates();
  window.addEventListener('online', checkForUpdates);
}
