// Updates of the installed app: whether a new version is there, and moving to
// it. In production the service worker holds the version, and a new worker
// waits until the rider reloads. The plain HTTP preview on the LAN has no
// worker; there the build id of the served HTML is compared instead. The
// simulator never checks.

/** The version line on the dashboard; `state` is "current", "available", "error" or empty while checking. */
export const release = $state({ text: 'Checking…', state: '' });

const workers = !__DEMO__ && import.meta.env.PROD && navigator.serviceWorker;
let registration: ServiceWorkerRegistration | undefined;
let reloading = false;
let lastTap: number | null = null;

/**
 * Whether a tap on the version line reloads the app.
 *
 * An available update or a failed check takes one tap; on the latest version
 * it takes a double tap. Mobile browsers can send two independent clicks for
 * a double tap, so they are timed here. Keep native keyboard and assistive
 * activation available: without a click count, they reload the latest
 * version at once.
 */
export function shouldReload(event: MouseEvent) {
  const state = release.state;
  if (state !== 'current') return state === 'available' || state === 'error';
  if (event.detail === 0) return true;
  const now = performance.now();
  const doubleTap = lastTap !== null && now - lastTap <= 450;
  lastTap = doubleTap ? null : now;
  return doubleTap;
}

function status(text: string, state = '') {
  lastTap = null;
  release.text = text;
  release.state = state;
}

/** Resolves when a worker reaches one of `states`; rejects when it becomes redundant or after 20 seconds. */
function waitFor(worker: ServiceWorker, states: ServiceWorkerState[]) {
  return new Promise<void>((resolve, reject) => {
    const timeout = setTimeout(
      () => finish(new Error('Update timed out')),
      20000
    );
    function finish(error?: Error) {
      clearTimeout(timeout);
      worker.removeEventListener('statechange', check);
      if (error) reject(error);
      else resolve();
    }
    function check() {
      if (states.includes(worker.state)) finish();
      else if (worker.state === 'redundant')
        finish(new Error('Incomplete update'));
    }
    worker.addEventListener('statechange', check);
    check();
  });
}

/**
 * Whether a newer version is ready. With a service worker it asks for an
 * update and waits for a new worker to install; without one it fetches
 * index.html and compares the build id.
 */
async function latest() {
  if (workers) {
    if (!registration) {
      registration = await workers.register('./sw.js', {
        updateViaCache: 'none'
      });
    }
    if (registration) {
      // The first install also passes through 'installed' before activation.
      const hadActiveWorker = !!registration.active;
      if (hadActiveWorker) await registration.update();
      if (registration.installing) {
        await waitFor(registration.installing, [
          'installed',
          'activating',
          'activated'
        ]);
      }
      return hadActiveWorker && !!registration.waiting;
    }
  }

  // Plain HTTP on the LAN has no service worker. Check the actual HTML,
  // including rebuilds at the same commit, before leaving a working page.
  const response = await fetch('./index.html', {
    cache: 'no-store',
    signal: AbortSignal.timeout(10000)
  });
  if (!response.ok) throw new Error('Preview unavailable');
  const build = (await response.text()).match(/data-build="([a-f0-9]+)"/)?.[1];
  if (import.meta.env.PROD && !build) throw new Error('Missing build ID');
  return build !== document.documentElement.dataset.build;
}

/** Checks for an update and sets the version line to match. */
async function check() {
  if (reloading || document.hidden) return;
  try {
    const available = await latest();
    if (reloading) return;
    if (available) status('Update available', 'available');
    else status('You are on the latest version', 'current');
  } catch (error) {
    if (!reloading)
      status(
        navigator.onLine ? 'Check failed · Retry' : 'Offline · Retry',
        'error'
      );
    if (navigator.onLine) console.warn('Companion update unavailable', error);
  }
}

/** Checks for updates now, and whenever the app comes back into view or online. */
export function setupUpdates() {
  document.addEventListener('visibilitychange', check);
  window.addEventListener('pageshow', (event) => {
    if (event.persisted) check();
  });
  window.addEventListener('online', check);
  check();
}

/** Activates a waiting worker, if there is one, and reloads into the new version. */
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
    status(
      navigator.onLine ? 'Update failed · Retry' : 'Offline · Retry',
      'error'
    );
  }
}
