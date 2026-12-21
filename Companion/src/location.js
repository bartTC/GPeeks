import { clock, locationSource, preferences } from '#ride-runtime';
import { distanceText, integer, km } from './numbers.js';
import { limits, setupLimits } from './settings.js';
import { RidePosition, maxAge, qualityIssue } from './position.js';

// Reading a permission state never requires a position.
const find = selector => document.querySelector(selector);
const request = find('#request');
find('#location').onclick = () => {
  find('#preferences').close();
  find('#access').showModal();
};
const help = find('#location-help');
const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const safari = /Safari/.test(navigator.userAgent) && !/Chrome|CriOS|FxiOS|EdgiOS|Android/.test(navigator.userAgent);
help.dataset.device = ios && navigator.standalone ? 'home' :
  ios && safari ? 'ios' : safari && /Mac/.test(navigator.platform) ? 'mac' : 'browser';

const states = {
  granted: ['Location allowed', 'Location is ready.'],
  prompt: ['Enable location', 'Choose Allow when asked for your location.'],
  unknown: ['Check location access', 'Check whether you can use your location here.'],
  denied: ['Location blocked', ''],
  insecure: ['Location unavailable', 'Open the HTTPS link to use GPS.'],
  unavailable: ['Location unavailable', 'Turn on Location Services and open this ride in a browser with location access.'],
  inaccurate: ['Low accuracy', 'Move into the open and try again.'],
  stale: ['Outdated location', 'Wait a moment and try again.'],
  checking: ['Checking location…', 'Looking for your position…'],
  retry: ['Location not found', 'Move into the open and try again.']
};

const output = find('#position');
export const positionEvents = new EventTarget();
function notify() {
  updateNotice();
  positionEvents.dispatchEvent(new Event('change'));
}
const messages = {
  waiting: 'Finding position…', inaccurate: 'Low accuracy', ambiguous: 'Route position unclear',
  stale: 'Outdated location', unavailable: 'Location unavailable', timeout: 'Location timed out',
  denied: 'Location blocked', finished: 'Finished!'
};

function display(position) {
  const { status, offset, target, at, remaining, timestamp, accuracy } = position;
  const precision = accuracy == null ? '' : ' · ±' + integer(Math.ceil(accuracy)) + ' m';
  const distance = distanceText(remaining);
  let text = messages[status] + precision;
  if (status === 'off-track') {
    text = 'Off track by ' + integer(offset) + ' m' + precision +
      '\n' + distance + ' direct to ' + target.name + ' · Times approximate';
  } else if (status === 'on-track') {
    const visit = at && (at.name + (at.stop ? ' · Planned break ' + integer(at.stop / 60) + ' min' : ''));
    text = 'On track' + precision + '\n' + (visit || distance + ' to ' + target.name);
  } else if (timestamp != null && status !== 'finished') {
    const lastTime = new Date(timestamp * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    text += '\nLast fix ' + lastTime + ' · km ' + km(position.distance);
  }
  output.dataset.state = status;
  output.hidden = false;
  if (output.textContent !== text) output.textContent = text;
  notify();
}

export let currentPosition = null;
let permission;
let querying = false;
let previouslyLive = false;
let access = 'unknown';
let enabled = false;
let watch = null;
let cancelExpiry;
let generation = 0;
let saveProgress;
const stoppedKey = 'gpeeks-companion:location-off';
let stopped = false;
try { stopped = preferences?.getItem(stoppedKey) === '1'; } catch { /* Memory only. */ }
let savedFix;
let recheck;
// A single in-memory fix also serves the map. Route ambiguity does not
// prevent placing the GPS dot, but a stale or imprecise fix does.
let latestFix;
export function mapLocation() {
  if (!latestFix || document.hidden || qualityIssue(latestFix, clock.now(), limits.maxAccuracy)) return null;
  return { lat: latestFix.coords.latitude, lon: latestFix.coords.longitude };
}

setupLimits(next => {
  currentPosition?.setLimits(next);
  recheck?.();
});

function save(force = false) {
  const fix = currentPosition?.last;
  if (!force && savedFix && fix?.target === savedFix.target && fix.at === savedFix.at &&
      fix.timestamp - savedFix.timestamp < 15) return;
  savedFix = fix;
  saveProgress?.({ progress: currentPosition.snapshot(), liveLocation: previouslyLive });
}

const accuracyLabel = find('#gps-accuracy');
const notice = find('#gps-notice');
const action = notice.querySelector('button');
action.addEventListener('click', () => {
  if (notice.dataset.state === 'denied') find('#location').click();
  else if (!enabled) request.click();
  else {
    suspend();
    resume();
  }
});

function updateNotice() {
  if (!currentPosition) return;
  const { status, accuracy, timestamp } = currentPosition.state;
  accuracyLabel.hidden = !enabled || accuracy == null;
  if (!accuracyLabel.hidden) {
    const metres = integer(Math.ceil(accuracy)) + ' m';
    accuracyLabel.querySelector('span').textContent = metres;
    accuracyLabel.setAttribute('aria-label', 'GPS accuracy ' + metres);
  }
  const problem = ['insecure', 'denied', 'unavailable'].includes(access);
  const state = enabled ? status : problem ? access :
    stopped ? 'disabled' : querying ? 'waiting' : 'prompt';
  notice.hidden = status === 'finished' || state === 'on-track' || state === 'off-track';
  if (notice.hidden) return;
  const last = timestamp == null ? '' : 'Last position at ' +
    new Date(timestamp * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) + '.';
  const hints = {
    disabled: ['Location disabled', last || 'Tap Enable to resume live location.', 'Enable'],
    prompt: ['Enable location', last || 'Tap Enable, then choose Allow.', 'Enable'],
    denied: ['Location blocked', 'Allow location for this site.', 'Show steps'],
    insecure: ['GPS unavailable here', states.insecure[1]],
    waiting: ['Finding location…', last],
    inaccurate: ['Low GPS accuracy' + (accuracy == null ? '' : ' · ±' + integer(Math.ceil(accuracy)) + ' m'),
      last || 'Move into the open.'],
    ambiguous: ['Route position unclear', 'Check again further along the route.'],
    stale: ['Location out of date', last || 'Waiting for GPS.', 'Retry'],
    timeout: ['No GPS signal', last || 'Move into the open.', 'Retry'],
    unavailable: ['GPS unavailable', enabled ? 'Move into the open and try again.' : states.unavailable[1],
      enabled ? 'Retry' : '']
  };
  const [title, hint, label] = hints[state];
  notice.dataset.state = state;
  const elements = [notice.querySelector('strong'), notice.querySelector('span'), action];
  [title, hint, label || ''].forEach((value, i) => {
    if (elements[i].textContent !== value) elements[i].textContent = value;
  });
  action.hidden = !label;
}

function showState(state) {
  access = state;
  const [label, info] = states[state];
  const finished = currentPosition?.state.status === 'finished';
  const live = currentPosition && locationSource.source?.watchPosition && !finished;
  find('#location').dataset.state = state;
  find('#location span').textContent = finished ? 'Ride finished' : enabled ? 'Live location' : label;
  find('#access-title').textContent = state === 'denied' ? 'Location blocked' : 'Location access';
  help.hidden = finished || state !== 'denied';
  find('#access-info').textContent = finished ? 'Live location stopped at the finish.' :
    enabled ? 'Live location is on.' :
    live && ['granted', 'unknown'].includes(state) ? 'Show your position on this ride.' : info;
  request.hidden = finished || ['checking', 'unavailable', 'insecure'].includes(state) ||
    (!live && state === 'granted');
  if (live) request.textContent = enabled ? 'Stop live location' : state === 'denied' ? 'Try again' : 'Use live location';
  else request.textContent = state === 'prompt' ? 'Allow location' : state === 'unknown' ? 'Check location' : 'Try again';
  updateNotice();
}

// A cleared watch can still have callbacks queued. Invalidate those on
// suspension, permission changes and replacement of the current file.
function suspend() {
  generation++;
  latestFix = null;
  recheck = null;
  cancelExpiry?.();
  if (watch !== null) locationSource.source?.clearWatch(watch);
  watch = null;
}

export function setActiveRide(session, saved, onChange) {
  suspend();
  enabled = false;
  const gps = new RidePosition(session, limits);
  currentPosition = gps;
  gps.restore(saved?.progress);
  // Older saves have no flag. Only a validated route position proves prior use.
  previouslyLive = saved?.liveLocation === true || (saved?.liveLocation == null && !!gps.last);
  session.onSpeedChange = speed => {
    gps.updateDeparture(speed.now);
    onChange({ speed, progress: gps.snapshot() });
  };
  saveProgress = onChange;
  savedFix = currentPosition.last;
  output.hidden = true;
  if (currentPosition.last) display(currentPosition.state);
  // A new file selection can start a first request. A restore needs evidence
  // of earlier access or an explicit grant from the browser.
  const state = !locationSource.secure ? 'insecure' :
    locationSource.source?.watchPosition ? access : 'unavailable';
  permissionChanged(state, saved === undefined);
}

function resume() {
  if (!enabled || document.hidden || watch !== null || currentPosition.state.status === 'finished') return;
  const token = generation;
  const gps = currentPosition;
  display(gps.unavailable('waiting'));
  function success(position) {
    if (token !== generation || document.hidden) return;
    if (gps.last && position.timestamp / 1000 < gps.last.timestamp && gps.state.status !== 'waiting') return;
    cancelExpiry?.();
    // Keep at most one fix for reclassification while the watch is visible.
    recheck = () => {
      if (clock.now() - position.timestamp / 1000 <= maxAge) success(position);
    };
    const firstReading = !previouslyLive;
    previouslyLive = true;
    const state = gps.update(position);
    const reliable = state.status === 'on-track' || state.status === 'off-track' || state.status === 'ambiguous';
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
    if (firstReading || state === gps.last) save(firstReading || state.status === 'finished');
    showState('granted');
  }
  function failed(error) {
    if (token !== generation || document.hidden) return;
    cancelExpiry?.();
    recheck = latestFix = null;
    if (error.code === 1) return permissionChanged('denied');
    display(gps.unavailable(error.code === 3 ? 'timeout' : 'unavailable'));
  }
  try {
    watch = locationSource.source.watchPosition(success, failed,
      { enableHighAccuracy: true, maximumAge: 0, timeout: 15000 });
  } catch {
    enabled = false;
    suspend();
    display(gps.unavailable('unavailable'));
    showState('unavailable');
  }
}

function permissionChanged(state, opening = false) {
  const blocked = ['denied', 'unavailable', 'insecure'].includes(state);
  if (state === 'denied' && previouslyLive) {
    previouslyLive = false;
    if (!enabled) save(true);
  }
  if (enabled && blocked) {
    enabled = false;
    suspend();
    display(currentPosition.unavailable(state));
    save(true);
  }
  // Safari can return prompt after reload even when a watch succeeds
  // without a dialog. Wait for the initial query before using this fallback.
  const resumeRide = previouslyLive && !querying && (state === 'prompt' || state === 'unknown');
  const start = !blocked && !enabled && !stopped && currentPosition &&
    currentPosition.state.status !== 'finished' && (state === 'granted' || opening || resumeRide);
  if (start) enabled = true;
  showState(state);
  if (start) resume();
}

async function checkPermission() {
  if (access === 'checking' || querying) return;
  if (!locationSource.secure) return permissionChanged('insecure');
  if (!locationSource.source || (currentPosition && !locationSource.source.watchPosition)) {
    return permissionChanged('unavailable');
  }
  if (!permission) {
    querying = true;
    try {
      permission = await locationSource.permission();
      permission.onchange = () => {
        if (access !== 'checking') permissionChanged(permission.state);
      };
    } catch {
      permission = null;
    } finally {
      querying = false;
    }
  }
  // An inconclusive check on return cannot overturn a denial from GPS.
  if (access === 'denied' && permission?.state !== 'granted') return;
  if (access !== 'checking') permissionChanged(permission?.state ?? 'unknown');
}

request.onclick = () => {
  if (currentPosition?.state.status === 'finished') return;
  if (currentPosition && locationSource.source?.watchPosition) {
    enabled = !enabled;
    stopped = !enabled;
    if (stopped) previouslyLive = false;
    try {
      if (stopped) preferences?.setItem(stoppedKey, '1');
      else preferences?.removeItem(stoppedKey);
    } catch { /* Memory only. */ }
    if (enabled) resume();
    else {
      suspend();
      output.hidden = true;
      if (currentPosition.state.status !== 'finished') currentPosition.unavailable('stale');
      notify();
    }
    save(true);
    showState(access);
    find('#access').close();
    return;
  }
  showState('checking');
  try {
    locationSource.source.getCurrentPosition(
      position => {
        const issue = qualityIssue(position, clock.now(), limits.maxAccuracy);
        showState(issue ?? 'granted');
        if (!issue || issue === 'inaccurate') {
          find('#access-info').textContent += ' Accuracy ±' + integer(Math.ceil(position.coords.accuracy)) + ' m.';
        }
      },
      error => showState(error.code === 1 ? 'denied' : 'retry'),
      { timeout: 10000 }
    );
  } catch { showState('unavailable'); }
};

function onReturn() {
  if (document.hidden) return;
  checkPermission();
  resume();
}
function onHide() {
  if (enabled && currentPosition.last !== savedFix) save(true);
  suspend();
  notify();
}
document.addEventListener('visibilitychange', () => document.hidden ? onHide() : onReturn());
window.addEventListener('pagehide', onHide);
window.addEventListener('pageshow', onReturn);
checkPermission();
