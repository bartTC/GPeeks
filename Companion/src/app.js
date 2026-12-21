import { readGPX } from './gpx.js';
import { RideSession } from './forecast.js';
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

openButton.onclick = () => picker.click();
find('#retry').onclick = () => {
  error.close();
  picker.click();
};

picker.onchange = async () => {
  const file = picker.files[0];
  if (!file) return;
  picker.value = '';
  openButton.disabled = true;
  find('#open span').textContent = 'Opening…';
  let ride;
  try {
    ride = await readGPX(file);
  } catch {
    showError('Could not read the file. Check that it is downloaded to your device and try again.');
    return;
  } finally {
    openButton.disabled = false;
    find('#open span').textContent = 'Open GPX';
  }
  if (!ride?.hasLine) {
    showError('Choose a GPX file with at least two valid points in one track segment or route.');
    return;
  }
  currentSession = new RideSession(ride);
  currentRide = ride;
  setActiveRide(currentSession);
  const { points, kind, waypoints } = currentRide;
  route.querySelector('strong').textContent = file.name;
  route.querySelector('span').textContent =
    points.length.toLocaleString('en') + ' ' + kind + ' points · ' + waypoints.length +
    (waypoints.length === 1 ? ' waypoint' : ' waypoints');
  route.hidden = false;
};

// A pending worker activates once the previous version is no longer in use.
if ('serviceWorker' in navigator) {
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
