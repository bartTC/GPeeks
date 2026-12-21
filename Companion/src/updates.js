const button = document.querySelector('#reload');
const label = button.querySelector('span');
const workers = !__DEMO__ && import.meta.env.PROD && navigator.serviceWorker;
let registration;
let reloading = false;
let lastTap = null;

// Mobile browsers can send two independent clicks for a double tap.
// Keep native keyboard and assistive activation available.
export function shouldReload(event) {
  const state = button.dataset.state;
  if (state !== 'current') return state === 'available' || state === 'error';
  if (event.detail === 0) return true;
  const now = performance.now();
  const doubleTap = lastTap !== null && now - lastTap <= 450;
  lastTap = doubleTap ? null : now;
  return doubleTap;
}

function status(text, state = '') {
  lastTap = null;
  label.textContent = text;
  button.dataset.state = state;
  button.title = state === 'current' ? 'Double-tap to reload' : '';
}

function waitFor(worker, states) {
  return new Promise((resolve, reject) => {
    const timeout = setTimeout(() => finish(new Error('Update timed out')), 20000);
    function finish(error) {
      clearTimeout(timeout);
      worker.removeEventListener('statechange', check);
      if (error) reject(error);
      else resolve();
    }
    function check() {
      if (states.includes(worker.state)) finish();
      else if (worker.state === 'redundant') finish(new Error('Incomplete update'));
    }
    worker.addEventListener('statechange', check);
    check();
  });
}

async function latest() {
  if (workers) {
    if (!registration) {
      registration = await workers.register('./sw.js', { updateViaCache: 'none' });
    }
    if (registration) {
      // The first install also passes through 'installed' before activation.
      const hadActiveWorker = !!registration.active;
      if (hadActiveWorker) await registration.update();
      if (registration.installing) {
        await waitFor(registration.installing, ['installed', 'activating', 'activated']);
      }
      return hadActiveWorker && !!registration.waiting;
    }
  }

  // Plain HTTP on the LAN has no service worker. Check the actual HTML,
  // including rebuilds at the same commit, before leaving a working page.
  const response = await fetch('./index.html', { cache: 'no-store', signal: AbortSignal.timeout(10000) });
  if (!response.ok) throw new Error('Preview unavailable');
  const build = (await response.text()).match(/data-build="([a-f0-9]+)"/)?.[1];
  if (import.meta.env.PROD && !build) throw new Error('Missing build ID');
  return build !== document.documentElement.dataset.build;
}

async function check() {
  if (reloading || document.hidden) return;
  try {
    const available = await latest();
    if (reloading) return;
    if (available) status('Update available', 'available');
    else status('You are on the latest version', 'current');
  } catch (error) {
    if (!reloading) status(navigator.onLine ? 'Check failed · Retry' : 'Offline · Retry', 'error');
    if (navigator.onLine) console.warn('Companion update unavailable', error);
  }
}

export function setupUpdates() {
  document.querySelector('#revision').textContent = __REVISION__;
  document.addEventListener('visibilitychange', check);
  window.addEventListener('pageshow', event => { if (event.persisted) check(); });
  window.addEventListener('online', check);
  check();
}

export async function reloadLatest() {
  reloading = true;
  status('Checking…');
  try {
    await latest();
    const waiting = registration?.waiting;
    if (waiting) {
      status('Updating…');
      waiting.postMessage({ type: 'activate-update' });
      await waitFor(waiting, ['activated']);
    }
    window.location.reload();
  } catch {
    reloading = false;
    status(navigator.onLine ? 'Update failed · Retry' : 'Offline · Retry', 'error');
  }
}
