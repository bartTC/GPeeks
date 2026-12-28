/**
 * The open ride: opening a file, saving it, and restoring it at launch.
 *
 * One ride is open at a time. It is saved in IndexedDB with its progress; when
 * a write finds that another window has replaced the ride, this window stops
 * saving and says so. The simulator build opens its sample and saves nothing.
 */
import type { SavedRide } from '../lib/storage.ts';
import { clock, demoRide } from '#ride-runtime';
import {
  loadRide,
  replaceRide,
  restartRide,
  storeEdits,
  updateRide
} from '../lib/storage.ts';
import { GPXCompatibilityError, readGPX } from '../lib/gpx.ts';
import { routeFinish } from '../lib/route-rows.ts';
import { RideSession } from '../lib/forecast.ts';
import { RideProperties, readEdits, type RideEdits } from '../lib/edits.ts';
import { propertiesChanged, setActiveRide } from './location.svelte.ts';
import { settings } from './settings.svelte.ts';

/** The reactive state of the open ride, and the notice shown on the dashboard. */
class ActiveRide {
  // A new session replaces the whole GPX. Never proxy its thousands of points.
  currentSession = $state.raw<RideSession | null>(null);
  get currentRide() {
    return this.currentSession?.ride ?? null;
  }

  visibleWaypoints = $derived.by(() => {
    const route = this.currentRide;
    if (!route) return [];
    const { destination } = routeFinish(route);
    return route.waypoints.filter(
      (p) =>
        !p.hidden && (p.distance !== route.totalDistance || p === destination)
    );
  });

  edits = $state.raw<RideEdits>({});
  get notes() {
    return this.edits.notes ?? this.currentRide?.notes ?? '';
  }
  get start() {
    return this.edits.start !== undefined
      ? this.edits.start
      : this.currentRide?.settings?.start;
  }
  message = $state('');
  saved = $state(false);
  private timer?: number;

  /** Shows a message on the dashboard; one that confirms a save goes away after 3.5 seconds. */
  notice(message: string, saved = false) {
    clearTimeout(this.timer);
    this.message = message;
    this.saved = saved;
    if (saved) this.timer = window.setTimeout(() => this.notice(''), 3500);
  }
}

/** The open ride, shared by every view. */
export const ride = new ActiveRide();

let activeId: string | null;
let replaced = false;
let speedPromptShown = false;
let properties: RideProperties;
let editVersion = 0;
let editNoticeShown = false;

/** The simulator and a first import without storage can only keep edits in memory. */
export function localEditsAvailable() {
  return !__DEMO__ && activeId !== null;
}

/** One explanation for both editors, including after a reset of the same ride. */
export function needsEditNotice() {
  return !editNoticeShown;
}

/** Remember consent only after the rider continues. */
export function acceptEditNotice() {
  editNoticeShown = true;
  void saveChanges(activeId, { editNoticeShown });
}

/** Publish a whole edit only after the storage transaction has committed. */
export async function applyEdits(session: RideSession, edits: RideEdits) {
  const stale = 'This ride changed in another window. Reload before editing.';
  if (replaced || session !== ride.currentSession) return stale;
  const id = activeId;
  if (!__DEMO__ && id) {
    try {
      if (
        !(await storeEdits(id, editVersion, edits)) ||
        id !== activeId ||
        ride.currentSession !== session
      )
        return stale;
    } catch {
      return 'Could not save your changes. Check device storage and try again.';
    }
    editVersion++;
  }
  const routeChanged =
    edits.start !== ride.edits.start ||
    edits.cutoff !== ride.edits.cutoff ||
    edits.waypoints !== ride.edits.waypoints;
  properties.apply(edits);
  ride.edits = edits;
  if (routeChanged) {
    session.plan = session.previewPlan();
    propertiesChanged();
  }
  return '';
}

/** Offer a missing average once for this import, including across reloads. */
export function takeSpeedPrompt() {
  const session = ride.currentSession;
  if (speedPromptShown || !session?.ride.totalDistance || session.speed != null)
    return false;
  speedPromptShown = true;
  void saveChanges(activeId, { speedPromptShown });
  return true;
}

/**
 * Whether reloading may go ahead: always, unless the open ride is not saved and
 * the rider declines to lose it.
 */
export function canReload() {
  return (
    !ride.currentRide ||
    !!activeId ||
    confirm('This ride is not saved. Reload and lose this copy?')
  );
}

/**
 * Asks for persistent storage, and asks the service worker whether it has
 * every file of the app, so the dashboard can confirm the ride works offline.
 */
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
  if (
    activeId === id &&
    registration.scope === new URL('.', document.baseURI).href
  ) {
    registration.active?.postMessage({ type: 'check-offline', id });
  }
}

async function saveChanges(id: string | null, changes: SavedRide) {
  if (__DEMO__ || !id || id !== activeId) return;
  try {
    if (!(await updateRide(id, changes)) && id === activeId) {
      replaced = true;
      activeId = null;
      ride.notice(
        'This ride was replaced in another window. Changes here will not be saved.'
      );
    }
  } catch {
    if (id === activeId)
      ride.notice('Could not save your latest progress. Check device storage.');
  }
}

/**
 * Makes a session the open ride and starts following it.
 *
 * `id` is the id of the saved copy, null for a ride that is not saved.
 * Progress is saved only while that id still owns the stored ride.
 */
function activate(
  session: RideSession,
  id: string | null,
  saved?: SavedRide,
  stored?: { version: number; values: RideEdits }
) {
  if (session.ride !== ride.currentRide) {
    properties = new RideProperties(session.ride);
    editVersion = stored?.version ?? 0;
    ride.edits = readEdits(session.ride, stored?.values);
    if (stored) {
      properties.apply(ride.edits);
      session.plan = session.previewPlan();
    }
  }
  editNoticeShown = !!saved?.editNoticeShown || editVersion > 0;
  ride.currentSession = session;
  replaced = false;
  activeId = id;
  ride.notice('');
  speedPromptShown = saved?.speedPromptShown === true;
  const save = (changes: SavedRide) => saveChanges(id, changes);
  if (__DEMO__)
    demoRide!.load(
      session,
      () => setActiveRide(session, undefined, save),
      () => settings.units
    );
  else setActiveRide(session, saved, save);
}

/** Start the same plan again. Keep edits, but discard all previous visits and times. */
export async function resetRide() {
  const current = ride.currentSession;
  if (!current) return 'No ride is open.';
  if (replaced) return 'The saved ride changed. Reload before resetting it.';
  const next = new RideSession(current.ride, current.breaks);
  const manual = current.speedChanges.at(-1);
  if (manual) next.applySpeed(manual.speed, { distance: 0, now: clock.now() });
  const saved: SavedRide = {
    breaks: next.breaks,
    speed: next.speedChanges.at(-1),
    speedPromptShown,
    editNoticeShown,
    awaitingStart: true
  };
  let id = activeId;
  if (!__DEMO__ && id) {
    try {
      id = await restartRide(id, saved, editVersion);
    } catch {
      return 'Could not reset the ride. Check device storage and try again.';
    }
    if (!id || current !== ride.currentSession)
      return 'The saved ride changed. Reload before resetting it.';
  }
  activate(next, id, saved);
  ride.notice(next.activity + ' reset', true);
  return '';
}

/**
 * Opens the saved ride with its latest speed and route position. A saved
 * copy that cannot be read is reported, and a bad saved speed is ignored.
 */
async function restore() {
  try {
    const { file, session, edits } = await loadRide();
    if (!file) return;
    if (!file.id || !file.name || !(file.bytes instanceof ArrayBuffer))
      throw new Error('Invalid copy');
    const parsed = await readGPX(new File([file.bytes], file.name));
    if (!parsed?.hasLine) throw new Error('Incomplete GPX');
    const saved = session?.id === file.id ? session : null;
    const restored = new RideSession(parsed, saved?.breaks);
    if (saved?.speed) {
      try {
        restored.applySpeed(saved.speed.speed, saved.speed);
      } catch {
        /* A bad speed must not hide a valid GPX. */
      }
    }
    activate(
      restored,
      file.id,
      saved ?? {},
      edits?.id === file.id ? edits : undefined
    );
  } catch (error) {
    ride.notice(
      error instanceof GPXCompatibilityError
        ? error.message
        : 'Could not load a saved ride. Use Open GPX to choose a file.'
    );
  }
}

/**
 * Opens the ride at launch: the saved one, or the sample in the simulator.
 * Also listens for the worker's answer that the ride is available offline.
 */
export async function startup() {
  if (__DEMO__) {
    if (!demoRide) throw new Error('Missing simulator runtime');
    if (demoRide.replay)
      return demoRide.openReplay((route) =>
        activate(new RideSession(route), null)
      );
    const sample = await readGPX(demoRide.file);
    if (!sample) throw new Error('Missing sample ride');
    activate(new RideSession(sample), null);
    return;
  }
  navigator.serviceWorker?.addEventListener('message', ({ data }) => {
    if (
      data?.type === 'offline-status' &&
      data.id === activeId &&
      data.ready &&
      !ride.message
    ) {
      ride.notice('✓ Route available offline', true);
    }
  });
  await restore();
}

/**
 * Opens a file the rider chose and saves it as the new ride.
 *
 * When saving fails, an earlier ride stays as it was and the error is shown;
 * without an earlier ride, the new one is open in this window only.
 */
export async function openFile(
  file: File,
  showError: (message: string) => void
) {
  try {
    const bytes = await file.arrayBuffer();
    const parsed = await readGPX(new File([bytes], file.name));
    if (!parsed?.hasLine) {
      showError(
        'Choose a GPX file with at least two valid points in one track segment or route.'
      );
      return;
    }
    const session = new RideSession(parsed);
    if (__DEMO__) return activate(session, null);
    let id;
    try {
      id = await replaceRide(file.name, bytes);
    } catch {
      if (activeId) {
        showError(
          'Could not save the new ride. Check device storage. Your previous ride is unchanged.'
        );
        return;
      }
      activate(session, null);
      ride.notice(
        'Storage unavailable. This ride is open in this window only.'
      );
      return;
    }
    activate(session, id);
    checkOffline(id).catch(() => {
      if (id === activeId)
        ride.notice(
          session.activity + ' saved. Could not verify offline availability.'
        );
    });
  } catch (error) {
    showError(
      error instanceof GPXCompatibilityError
        ? error.message
        : 'Could not read the file. Check that it is downloaded to your device and try again.'
    );
  }
}
