/**
 * Live location: the permission, the GPS watch, and what the interface says
 * about them.
 *
 * This joins the browser to `RidePosition`. It asks for and follows the
 * location permission, and runs a watch only while a ride is open, the page
 * is visible and the rider has not switched live location off. Each fix goes
 * to the ride's `RidePosition`; the result is shown through `gpsUI`,
 * announced on `positionEvents`, and the route position is saved now and
 * then. Coordinates stay in memory, for the dot on the map.
 */
import type { RideSession } from '../lib/forecast.ts';
import type { Waypoint } from '../lib/types.ts';
import type { SavedRide } from '../lib/storage.ts';
import type {
  Reading,
  Located,
  PositionState,
  Limits
} from '../lib/position.ts';
import { clock, locationSource, preferences } from '#ride-runtime';
import { integer } from '../lib/numbers.ts';
import { settings } from './settings.svelte.ts';
import { RidePosition, maxAge, qualityIssue } from '../lib/position.ts';

/**
 * The texts and states of the location button, the access dialog, the
 * position line in Settings and the banner over the timeline.
 */
export const gpsUI = $state({
  state: 'unknown',
  label: 'Checking location access…',
  title: 'Location access',
  info: '',
  showHelp: false,
  hideRequest: false,
  request: 'Allow location',
  position: null as { status: string; text: string } | null,
  notice: null as {
    state: string;
    title: string;
    hint: string;
    label?: string;
  } | null
});

/**
 * Opens the location access dialog in place of Settings. Reading a
 * permission state never requires a position.
 */
export function showAccess() {
  document.querySelector<HTMLDialogElement>('#preferences')!.close();
  document.querySelector<HTMLDialogElement>('#access')!.showModal();
}

/** Includes iPads that identify as a Mac when requesting desktop sites. */
const ios =
  /iPhone|iPad|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const mac = navigator.platform.startsWith('Mac');
/** Offer the Apple Maps link on iPhone, iPad and Mac. */
export const showAppleMaps = ios || mac;

const safari =
  /Safari/.test(navigator.userAgent) &&
  !/Chrome|CriOS|FxiOS|EdgiOS|Android/.test(navigator.userAgent);
/**
 * Where the app runs, for the steps to allow location: on an iPhone home
 * screen, in Safari on iOS, in Safari on a Mac, or in another browser.
 */
export const device =
  ios && 'standalone' in navigator && navigator.standalone
    ? 'home'
    : ios && safari
      ? 'ios'
      : safari && mac
        ? 'mac'
        : 'browser';

const states = {
  granted: ['Location allowed', 'Location is ready.'],
  prompt: ['Enable location', 'Choose Allow when asked for your location.'],
  unknown: [
    'Check location access',
    'Check whether you can use your location here.'
  ],
  denied: ['Location blocked', ''],
  insecure: ['Location unavailable', 'Open the HTTPS link to use GPS.'],
  unavailable: [
    'Location unavailable',
    'Turn on Location Services and open this route in a browser with location access.'
  ],
  inaccurate: ['Low accuracy', 'Move into the open and try again.'],
  stale: ['Outdated location', 'Wait a moment and try again.'],
  checking: ['Checking location…', 'Looking for your position…'],
  retry: ['Location not found', 'Move into the open and try again.']
};

/**
 * Fires `change` for position and banner updates. The waypoint list also
 * listens for `breakchange` because editing a stop mutates the ride in place.
 */
export const positionEvents = new EventTarget();
function notify() {
  updateNotice();
  positionEvents.dispatchEvent(new Event('change'));
}
const messages: Record<string, string> = {
  waiting: 'Finding position…',
  inaccurate: 'Low accuracy',
  ambiguous: 'Route position unclear',
  stale: 'Outdated location',
  unavailable: 'Location unavailable',
  timeout: 'Location timed out',
  denied: 'Location blocked',
  finished: 'Finished!'
};

/**
 * Shows a position in the position line of Settings: its status and
 * accuracy, then the distance to the next waypoint or when the last fix was.
 */
function display(position: PositionState) {
  const { status, offset, target, at, remaining, timestamp, accuracy } =
    position;
  const precision =
    accuracy == null ? '' : ' · ±' + settings.units.short(Math.ceil(accuracy));
  const distance = settings.units.distanceText(remaining ?? 0);
  let text = messages[status] + precision;
  if (status === 'off-track') {
    text =
      'Off track by ' +
      settings.units.distanceText(offset!) +
      precision +
      '\n' +
      distance +
      ' direct to ' +
      target!.name +
      ' · Times approximate';
  } else if (status === 'on-track') {
    const visit =
      at &&
      at.name +
        (at.stop ? ' · Planned break ' + integer(at.stop / 60) + ' min' : '');
    text =
      'On track' +
      precision +
      '\n' +
      (visit || distance + ' to ' + target!.name);
  } else if (timestamp != null && status !== 'finished') {
    const lastTime = new Date(timestamp * 1000).toLocaleTimeString([], {
      hour: '2-digit',
      minute: '2-digit'
    });
    text +=
      '\nLast fix ' +
      lastTime +
      ' · ' +
      settings.units.distanceUnit +
      ' ' +
      settings.units.distance(position.distance!);
  }
  gpsUI.position = { status, text };
  notify();
}

/** Reformat the last fix without feeding it back into the tracker. */
export function refreshLocationUnits() {
  if (currentPosition && gpsUI.position) display(currentPosition.state);
  else updateNotice();
}

/** The tracker of the open ride, or null before a ride is open. */
export let currentPosition: RidePosition | null = null;
let permission: PermissionStatus | null;
let querying = false;
let previouslyLive = false;
let access: keyof typeof states = 'unknown';
let enabled = false;
let watch: number | null = null;
let cancelExpiry: (() => void) | undefined;
let generation = 0;
let saveProgress: ((data: SavedRide) => void) | undefined;
const stoppedKey = 'gpeeks-companion:location-off';
let stopped = false;
// A reset at the finish must not finish the new ride on the next fix.
let awaitingStart = false;
try {
  stopped = preferences?.getItem(stoppedKey) === '1';
} catch {
  /* Memory only. */
}
let savedFix: Located | null | undefined;
let recheck: (() => void) | null;
let latestFix: Reading | null;
/**
 * The rider's coordinates for the dot on the map, or null.
 *
 * A single in-memory fix also serves the map. Route ambiguity does not
 * prevent placing the GPS dot, but a stale or imprecise fix does, and so
 * does a hidden page.
 */
export function mapLocation() {
  if (
    !latestFix ||
    document.hidden ||
    qualityIssue(latestFix, clock.now(), settings.limits.maxAccuracy)
  )
    return null;
  return { lat: latestFix.coords.latitude, lon: latestFix.coords.longitude };
}

/**
 * Applies new distances from Settings and judges the latest fix again by them,
 * so the change shows at once.
 */
export function applyLimits(next: Limits) {
  currentPosition?.setLimits(next);
  recheck?.();
}

/** Refresh labels and forecasts without recording another GPS fix. */
export function propertiesChanged() {
  positionEvents.dispatchEvent(new Event('propertieschange'));
  if (currentPosition && gpsUI.position) display(currentPosition.state);
  else notify();
}

/** Update the forecast and persist a break with the position it was edited at. */
export function editBreak(point: Waypoint, seconds: number) {
  const gps = currentPosition;
  if (!gps?.editBreak(point, seconds)) return false;
  positionEvents.dispatchEvent(new Event('breakchange'));
  saveProgress?.({
    breaks: { ...gps.session.breaks },
    progress: gps.snapshot()
  });
  if (gps.last) display(gps.state);
  else notify();
  return true;
}

/**
 * The first route match must be saved even if an off-track reading just
 * enabled location. Throttle subsequent progress on the same leg.
 */
function save(force = false) {
  if (!currentPosition) return;
  const progress = currentPosition.snapshot();
  const fix = progress ? currentPosition.last : null;
  if (!force && !fix) return;
  if (
    !force &&
    savedFix &&
    fix?.target === savedFix.target &&
    fix.at === savedFix.at &&
    fix.timestamp - savedFix.timestamp < 15
  )
    return;
  savedFix = fix;
  saveProgress?.({
    progress,
    liveLocation: previouslyLive,
    awaitingStart
  });
}

/**
 * The banner's button: the steps to allow location when it is blocked, a
 * request when it is off, else a fresh watch.
 */
export function retryLocation() {
  if (access === 'denied') showAccess();
  else if (!enabled) requestLocation();
  else {
    suspend();
    resume();
  }
}

/**
 * Sets the banner over the timeline: none while on or off track or once
 * finished, otherwise what is wrong and what the rider can do about it.
 */
function updateNotice() {
  if (!currentPosition) return;
  const { status, accuracy, timestamp } = currentPosition.state;
  const problem = ['insecure', 'denied', 'unavailable'].includes(access);
  const state = enabled
    ? status
    : problem
      ? access
      : awaitingStart
        ? 'ready'
        : stopped
          ? 'disabled'
          : querying
            ? 'waiting'
            : 'prompt';
  if (status === 'finished' || state === 'on-track' || state === 'off-track') {
    gpsUI.notice = null;
    return;
  }
  const last =
    timestamp == null
      ? ''
      : 'Last position at ' +
        new Date(timestamp * 1000).toLocaleTimeString([], {
          hour: '2-digit',
          minute: '2-digit'
        }) +
        '.';
  const activity = currentPosition.session.activity;
  const hints: Record<string, string[]> = {
    ready: [
      activity + ' reset',
      'Enable live location when you’re ready to ' +
        activity.toLowerCase() +
        '.',
      'Enable'
    ],
    disabled: [
      'Location disabled',
      last || 'Tap Enable to resume live location.',
      'Enable'
    ],
    prompt: [
      'Enable location',
      last || 'Tap Enable, then choose Allow.',
      'Enable'
    ],
    denied: ['Location blocked', 'Allow location for this site.', 'Show steps'],
    insecure: ['GPS unavailable here', states.insecure[1]],
    waiting: ['Finding location…', last],
    inaccurate: [
      'Low GPS accuracy' +
        (accuracy == null
          ? ''
          : ' · ±' + settings.units.short(Math.ceil(accuracy))),
      last || 'Move into the open.'
    ],
    ambiguous: [
      'Route position unclear',
      'Check again further along the route.'
    ],
    stale: ['Location out of date', last || 'Waiting for GPS.', 'Retry'],
    timeout: ['No GPS signal', last || 'Move into the open.', 'Retry'],
    unavailable: [
      'GPS unavailable',
      enabled ? 'Move into the open and try again.' : states.unavailable[1],
      enabled ? 'Retry' : ''
    ]
  };
  const [title, hint, label] = hints[state];
  gpsUI.notice = { state, title, hint, label };
}

/** Records the permission state and sets the location button and the access dialog to match. */
function showState(state: keyof typeof states) {
  access = state;
  const [label, info] = states[state];
  const tracker = currentPosition;
  const finished = tracker?.state.status === 'finished';
  const live = tracker && locationSource.source?.watchPosition && !finished;
  gpsUI.state = state;
  gpsUI.label = finished
    ? tracker.session.activity + ' finished'
    : enabled
      ? 'Live location'
      : label;
  gpsUI.title = state === 'denied' ? 'Location blocked' : 'Location access';
  gpsUI.showHelp = !finished && state === 'denied';
  gpsUI.info = finished
    ? 'Live location stopped at the finish.'
    : enabled
      ? 'Live location is on.'
      : live && ['granted', 'unknown'].includes(state)
        ? 'Show your position on this route.'
        : info;
  gpsUI.hideRequest =
    finished ||
    ['checking', 'unavailable', 'insecure'].includes(state) ||
    (!live && state === 'granted');
  if (live)
    gpsUI.request = enabled
      ? 'Stop live location'
      : state === 'denied'
        ? 'Try again'
        : 'Use live location';
  else
    gpsUI.request =
      state === 'prompt'
        ? 'Allow location'
        : state === 'unknown'
          ? 'Check location'
          : 'Try again';
  updateNotice();
}

/**
 * Stops the GPS watch and forgets the latest fix.
 *
 * A cleared watch can still have callbacks queued. Invalidate those on
 * suspension, permission changes and replacement of the current file.
 */
function suspend() {
  generation++;
  latestFix = null;
  recheck = null;
  cancelExpiry?.();
  if (watch !== null) locationSource.source?.clearWatch?.(watch);
  watch = null;
}

/**
 * Starts following a ride that was opened or restored.
 *
 * The saved route position is taken up, and live location resumes if it was
 * on before. `onChange` saves progress and speed changes.
 */
export function setActiveRide(
  session: RideSession,
  saved: SavedRide | undefined,
  onChange: (data: SavedRide) => void
) {
  suspend();
  enabled = false;
  awaitingStart = saved?.awaitingStart === true;
  const gps = new RidePosition(session, settings.limits);
  currentPosition = gps;
  gps.restore(saved?.progress);
  // Older saves have no flag. Only a validated route position proves prior use.
  previouslyLive =
    saved?.liveLocation === true || (saved?.liveLocation == null && !!gps.last);
  session.onSpeedChange = (speed) => {
    gps.updateDeparture(speed.now);
    onChange({ speed, progress: gps.snapshot() });
  };
  saveProgress = onChange;
  savedFix = currentPosition.last;
  gpsUI.position = null;
  if (currentPosition.last) display(currentPosition.state);
  // A new file selection can start a first request. A restore needs evidence
  // of earlier access or an explicit grant from the browser.
  const state = !locationSource.secure
    ? 'insecure'
    : locationSource.source?.watchPosition
      ? access
      : 'unavailable';
  permissionChanged(state, saved === undefined);
}

/**
 * Starts the GPS watch when location is on, the page visible and the ride
 * not finished.
 *
 * Each fix updates the position, is set to go stale after `maxAge`, and is
 * saved; an error becomes an issue, or a denial. Callbacks of an earlier
 * watch are recognised by their generation and ignored.
 */
function resume() {
  if (
    !currentPosition ||
    !enabled ||
    document.hidden ||
    watch !== null ||
    currentPosition.state.status === 'finished'
  )
    return;
  const token = generation;
  const gps = currentPosition;
  display(gps.unavailable('waiting'));
  function success(position: Reading) {
    if (token !== generation || document.hidden) return;
    if (
      gps.last &&
      position.timestamp / 1000 < gps.last.timestamp &&
      gps.state.status !== 'waiting'
    )
      return;
    cancelExpiry?.();
    // Keep at most one fix for reclassification while the watch is visible.
    recheck = () => {
      if (clock.now() - position.timestamp / 1000 <= maxAge) success(position);
    };
    const firstReading = !previouslyLive;
    previouslyLive = true;
    const state = gps.update(position);
    const reliable =
      state.status === 'on-track' ||
      state.status === 'off-track' ||
      state.status === 'ambiguous';
    latestFix = reliable ? position : null;
    display(state);
    if (state.status === 'finished') {
      enabled = false;
      suspend();
    } else if (reliable) {
      cancelExpiry = clock.at(position.timestamp / 1000 + maxAge, () => {
        if (token === generation) {
          latestFix = null;
          recheck = null;
          display(gps.unavailable('stale'));
        }
      });
    }
    // Even an imprecise reading confirms access. Never store raw coordinates.
    if (firstReading || state === gps.last)
      save(firstReading || state.status === 'finished');
    showState('granted');
  }
  function failed(error: Pick<GeolocationPositionError, 'code'>) {
    if (token !== generation || document.hidden) return;
    cancelExpiry?.();
    recheck = latestFix = null;
    if (error.code === 1) return permissionChanged('denied');
    display(gps.unavailable(error.code === 3 ? 'timeout' : 'unavailable'));
  }
  try {
    watch = locationSource.source!.watchPosition!(success, failed, {
      enableHighAccuracy: true,
      maximumAge: 0,
      timeout: 15000
    });
  } catch {
    enabled = false;
    suspend();
    display(gps.unavailable('unavailable'));
    showState('unavailable');
  }
}

/**
 * Follows a new permission state: stops tracking when location is blocked,
 * and starts it when it is granted, when a file was just opened, or when it
 * was on before and Safari answers inconclusively.
 */
function permissionChanged(state: keyof typeof states, opening = false) {
  const blocked = ['denied', 'unavailable', 'insecure'].includes(state);
  if (state === 'denied' && previouslyLive) {
    previouslyLive = false;
    if (!enabled) save(true);
  }
  if (enabled && blocked) {
    enabled = false;
    suspend();
    if (currentPosition)
      display(
        currentPosition.unavailable(
          state === 'denied' || state === 'insecure' ? state : 'unavailable'
        )
      );
    save(true);
  }
  // Safari can return prompt after reload even when a watch succeeds
  // without a dialog. Wait for the initial query before using this fallback.
  const resumeRide =
    previouslyLive && !querying && (state === 'prompt' || state === 'unknown');
  const start =
    !blocked &&
    !enabled &&
    !stopped &&
    !awaitingStart &&
    currentPosition &&
    currentPosition.state.status !== 'finished' &&
    (state === 'granted' || opening || resumeRide);
  if (start) enabled = true;
  showState(state);
  if (start) resume();
}

/** Queries the permission state, once, and follows its changes from then on. */
async function checkPermission() {
  if (access === 'checking' || querying) return;
  if (!locationSource.secure) return permissionChanged('insecure');
  if (
    !locationSource.source ||
    (currentPosition && !locationSource.source.watchPosition)
  ) {
    return permissionChanged('unavailable');
  }
  if (!permission) {
    querying = true;
    try {
      permission = await locationSource.permission();
      permission.onchange = () => {
        if (gpsUI.state !== 'checking')
          permissionChanged(permission?.state ?? 'unknown');
      };
    } catch {
      permission = null;
    } finally {
      querying = false;
    }
  }
  // An inconclusive check on return cannot overturn a denial from GPS.
  if (access === 'denied' && permission?.state !== 'granted') return;
  if (gpsUI.state !== 'checking')
    permissionChanged(permission?.state ?? 'unknown');
}

/**
 * The main button of the access dialog.
 *
 * With a ride open it switches live location on or off, and remembers off
 * across launches. Without one it takes a single position to check access.
 */
export function requestLocation() {
  if (currentPosition?.state.status === 'finished') return;
  if (currentPosition && locationSource.source?.watchPosition) {
    enabled = !enabled;
    awaitingStart = false;
    stopped = !enabled;
    if (stopped) previouslyLive = false;
    try {
      if (stopped) preferences?.setItem(stoppedKey, '1');
      else preferences?.removeItem(stoppedKey);
    } catch {
      /* Memory only. */
    }
    if (enabled) resume();
    else {
      suspend();
      gpsUI.position = null;
      currentPosition.unavailable('stale');
      notify();
    }
    save(true);
    showState(access);
    document.querySelector<HTMLDialogElement>('#access')!.close();
    return;
  }
  showState('checking');
  try {
    locationSource.source!.getCurrentPosition!(
      (position) => {
        const issue = qualityIssue(
          position,
          clock.now(),
          settings.limits.maxAccuracy
        );
        showState(issue ?? 'granted');
        if (!issue || issue === 'inaccurate') {
          gpsUI.info +=
            ' Accuracy ±' +
            settings.units.short(Math.ceil(position.coords.accuracy)) +
            '.';
        }
      },
      (error) => showState(error.code === 1 ? 'denied' : 'retry'),
      { timeout: 10000 }
    );
  } catch {
    showState('unavailable');
  }
}

/** Checks permission again and resumes the watch when the page is visible again. */
function onReturn() {
  if (document.hidden) return;
  checkPermission();
  resume();
}
/** Saves the position and stops the watch when the page is hidden: there is no tracking in the background. */
function onHide() {
  if (enabled && currentPosition?.last !== savedFix) save(true);
  suspend();
  notify();
}
/**
 * Follows the page's visibility and checks permission for the first time;
 * returns the function that stops it.
 */
export function watchLocation() {
  const change = () => (document.hidden ? onHide() : onReturn());
  document.addEventListener('visibilitychange', change);
  window.addEventListener('pagehide', onHide);
  window.addEventListener('pageshow', onReturn);
  checkPermission();
  return () => {
    document.removeEventListener('visibilitychange', change);
    window.removeEventListener('pagehide', onHide);
    window.removeEventListener('pageshow', onReturn);
    suspend();
  };
}
