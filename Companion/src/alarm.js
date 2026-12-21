import { demoRide, preferences } from '#ride-runtime';
import { currentPosition, positionEvents } from './location.js';
import { duration } from './map.js';
import { numberWheel } from './wheel.js';

const find = selector => document.querySelector(selector);
const sheet = find('#alarm-sheet');
const hour = numberWheel(find('#alarm-hour'), 1, true);
const minute = numberWheel(find('#alarm-minute'), 1, true);
const options = [...find('#alarm-options').children];
const summary = find('#alarm-summary');
const details = find('#cutoffs');
const list = find('#cutoff-list');
const modes = [...find('#cutoff-mode').children];
const request = find('#alarm-request');
let hideRequest;
const submit = find('#set-alarm');
const guide = find('#shortcut');
const preferred = find('#default-break');
const requests = new WeakMap();

function read(key) {
  try { return preferences?.getItem('gpeeks-companion:' + key); } catch { return null; }
}
function save(key, value) {
  try { preferences?.setItem('gpeeks-companion:' + key, value); } catch { /* Memory only. */ }
}

function choices(minutes) {
  if (minutes <= 5) return [minutes === 1 ? 0 : Math.max(1, minutes - 2), minutes, minutes + 2];
  const step = Math.ceil(minutes / 25) * 5;
  return [Math.ceil((minutes - step) / 5) * 5, minutes, Math.floor((minutes + step) / 5) * 5];
}

function shortcutURL(time) {
  return 'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=' + encodeURIComponent(time);
}

function setupShortcut() {
  const help = find('#alarm-help');
  help.hidden = !!demoRide;
  if (demoRide) return;

  const settings = find('#preferences');
  const home = find('.phone');
  const appTitle = document.title;
  const test = find('#test-shortcut');
  const result = find('#test-result');
  const forget = find('#forget-shortcut');
  const field = find('#shortcut-prompt');
  const prompt = field.closest('details');
  const copy = find('#copy-prompt span');
  function status(ready) {
    help.querySelector('span').textContent = ready ? 'Marked ready ›' : 'Set up ›';
    forget.hidden = !ready;
  }
  function mark(ready) {
    save('shortcut', ready ? '1' : '0');
    status(ready);
  }
  status(read('shortcut') === '1');

  // Keep the guide in the offline app and give it its own browser history entry.
  function renderPage() {
    const active = location.hash === '#alarm-setup';
    if (active === !guide.hidden) return;
    if (active) settings.close();
    home.hidden = active;
    guide.hidden = !active;
    document.title = active ? 'Alarm shortcut · ' + appTitle : appTitle;
    if (active) {
      guide.scrollTop = 0;
      find('#shortcut-heading').focus({ preventScroll: true });
    } else {
      settings.showModal();
      help.focus();
    }
  }
  function returnToSettings() {
    if (history.state?.fromSettings) return history.back();
    history.replaceState(null, '', location.pathname + location.search);
    renderPage();
  }
  help.onclick = () => {
    prompt.open = false;
    copy.textContent = 'Copy prompt';
    find('#copy-status').textContent = '';
    showResult(false);
    history.pushState({ fromSettings: true }, '', '#alarm-setup');
    renderPage();
  };
  find('#shortcut-back').onclick = returnToSettings;
  window.addEventListener('popstate', renderPage);
  renderPage();

  function showResult(visible) {
    test.hidden = visible;
    result.hidden = !visible;
  }
  function goTo(title) {
    title.focus({ preventScroll: true });
    title.scrollIntoView({ block: 'start' });
  }
  find('#back-to-test').onclick = () => {
    showResult(false);
    goTo(find('#test-heading'));
  };
  // Use the same handoff as the timeline. Only the rider can confirm the result in Clock.
  test.href = '#';
  test.onclick = () => {
    const target = new Date(Date.now() + 10 * 60000);
    const time = [target.getHours(), target.getMinutes()].map(n => String(n).padStart(2, '0')).join(':');
    test.href = shortcutURL(time);
    find('#test-time').textContent = time;
    showResult(true);
    result.scrollIntoView({ block: 'nearest' });
  };
  find('#shortcut-confirm').onclick = () => { mark(true); returnToSettings(); };
  forget.onclick = () => { mark(false); };
  find('#shortcut-failed').onclick = () => {
    mark(false);
    showResult(false);
    goTo(find('#create-heading'));
  };
  find('#open-shortcut').href = 'shortcuts://open-shortcut?name=GPeeks%20Alarm';
  find('#create-shortcut').href = 'shortcuts://create-shortcut';
  find('#copy-prompt').onclick = async () => {
    try {
      await navigator.clipboard.writeText(field.value);
    } catch {
      if (guide.hidden) return;
      prompt.open = true;
      field.focus();
      field.select();
      field.setSelectionRange(0, field.value.length);
      let copied = false;
      try { copied = document.execCommand('copy'); } catch { /* Leave the text selected. */ }
      if (!copied) {
        find('#copy-status').textContent = 'Select Copy from the text menu.';
        return;
      }
    }
    copy.textContent = 'Copied ✓';
    find('#copy-status').textContent = '';
  };
}
setupShortcut();

function setupDuration() {
  for (let n = 5; n <= 120; n += 5) preferred.add(new Option(n + ' min', n));
  preferred.value = read('alarm-minutes');
  if (!preferred.value) preferred.value = '20';
  preferred.onchange = () => save('alarm-minutes', preferred.value);
}
setupDuration();

// Clock gets a local wall time. Keep that time fixed while the phone clock
// advances, even when the ride clock is paused in the website demo.
function nextAlarm(now) {
  const target = new Date(now);
  target.setHours(hour.value, minute.value, 0, 0);
  if (target <= now) {
    target.setDate(target.getDate() + 1);
    target.setHours(hour.value, minute.value, 0, 0);
  }
  return target.getHours() === hour.value && target.getMinutes() === minute.value ? target : null;
}

function after(minutes) {
  const target = new Date(Date.now() + minutes * 60000);
  hour.value = target.getHours();
  minute.value = target.getMinutes();
}

function marginText(seconds) {
  return duration(Math.abs(seconds)) + (seconds < 0 ? ' late' : ' margin');
}

function line(parent, tag, value) {
  const node = document.createElement(tag);
  node.textContent = value;
  parent.append(node);
  return node;
}

function upcomingPoints(ride) {
  const points = ride.waypoints.filter(p => !p.hidden && p.distance !== null);
  const finish = { id: 'finish', name: 'Finish', cutoff: ride.settings?.cutoff };
  const last = points.at(-1);
  // A named destination and the route can have different deadlines.
  if (last?.distance !== ride.totalDistance || (finish.cutoff && last.cutoff !== finish.cutoff)) points.push(finish);
  return points;
}

// A proposed break replaces only the wait already included at this position.
// All future stops, even hidden ones, are accounted for in the ride forecast.
function previewCutoffs(points, result, delay, time, interval, withAlarm) {
  const shift = delay - (result?.wait ?? 0);
  const critical = result?.critical;
  const rough = result?.approximate ? '≈ ' : '';
  const margin = critical ? critical.margin - shift : null;
  const name = points.find(p => p.id === critical?.id)?.name;
  summary.firstElementChild.textContent = critical ? 'Tightest cut-off · ' + name : 'Upcoming waypoints';
  summary.lastElementChild.textContent = critical ? rough + marginText(margin) : '';
  summary.classList.toggle('tight', margin !== null && margin < 1200);
  summary.classList.toggle('late', margin < 0);
  if (!details.open) return;
  const adjustment = withAlarm ? shift : 0;
  find('#cutoff-mode').hidden = !result;
  find('#cutoff-context').textContent = !result ? 'No arrival estimate' :
    withAlarm ? 'Leaving in ' + interval : 'Current forecast';
  const rows = new Map(result?.waypoints.map(row => [row.id, row]));
  rows.set('finish', result?.finish);
  const state = currentPosition.state;
  const items = [];
  for (const point of points) {
    const row = rows.get(point.id);
    if (result && !row) continue;
    if (!result && point.id !== 'finish' && state.distance != null) {
      if (point.distance < state.distance) continue;
      if (point.distance === state.distance && (state.at || point.id !== state.target.id)) continue;
    }
    const li = document.createElement('li');
    if (critical?.id === point.id) {
      li.className = 'critical';
      line(li, 'small', 'Tightest cut-off');
    }
    line(li, 'b', point.name);
    const info = [];
    if (row?.arrival != null) info.push('ETA ' + rough + time(row.arrival + adjustment));
    else if (row) info.push('In ' + duration(row.elapsed + adjustment));
    if (point.stop) info.push('Break ' + duration(point.stop));
    if (info.length) line(li, 'span', info.join(' · '));
    if (point.cutoff) line(li, 'span', 'Cut-off ' + time(Date.parse(point.cutoff) / 1000));
    if (row?.margin != null) {
      const remaining = row.margin - adjustment;
      const label = line(li, 'strong', rough + marginText(remaining));
      label.className = remaining < 0 ? 'late' : remaining < 1200 ? 'tight' : '';
    }
    items.push(li);
  }
  list.replaceChildren(...items);
}

export function openAlarm(session, stop, forecast, time) {
  const points = upcomingPoints(session.ride);
  let withAlarm = true;
  request.hidden = true;
  const key = stop?.stop ? stop.id : 'global';
  const planned = Math.round((stop?.stop ?? 0) / 60);
  // Clock takes only a time of day. A multi-day stop has no exact preset.
  const presets = choices(planned > 0 && planned < 1440 ? planned : Number(preferred.value));
  const now = Date.now();
  const lastRequest = requests.get(session);
  if (lastRequest && lastRequest.key === key &&
      now - lastRequest.sent < 120000 && lastRequest.target > now) {
    hour.value = lastRequest.target.getHours();
    minute.value = lastRequest.target.getMinutes();
  } else after(presets[1]);
  options.forEach((button, i) => {
    const minutes = presets[i];
    button.disabled = !minutes || minutes >= 1440;
    button.textContent = button.disabled ? '—' : minutes + ' min';
    button.onclick = () => { after(minutes); update(); };
  });
  const stamp = () => [hour.value, minute.value].map(n => String(n).padStart(2, '0')).join(':');
  function update() {
    const now = new Date();
    const target = nextAlarm(now);
    const delay = target ? (target - now) / 1000 : 0;
    const interval = duration(Math.ceil(delay / 60) * 60);
    const tomorrow = target && target.getDate() !== now.getDate();
    const label = target ? (tomorrow ? 'Tomorrow · in ' : 'In ') + interval :
      'This time is unavailable. Choose another time.';
    const output = find('#alarm-interval');
    if (output.textContent !== label) output.textContent = label;
    const done = currentPosition.state.status === 'finished';
    const result = done ? null : forecast();
    options.forEach((button, i) => {
      button.setAttribute('aria-pressed', !!target && Math.ceil(delay / 60) === presets[i]);
      const proposed = presets[i] * 60 - now.getSeconds() - now.getMilliseconds() / 1000;
      const risky = !button.disabled && result?.critical && result.critical.margin + result.wait <= proposed;
      button.classList.toggle('risky', !!risky);
      button.setAttribute('aria-label', button.textContent + (risky ? ', at risk of missing a cut-off' : ''));
    });
    summary.hidden = done || !target;
    if (summary.hidden) details.close();
    else previewCutoffs(points, result, delay, time, interval, withAlarm);
    submit.textContent = demoRide ? 'Preview only' : 'Set alarm';
    if (target && !demoRide) {
      submit.href = shortcutURL(stamp());
      submit.removeAttribute('aria-disabled');
    } else {
      submit.removeAttribute('href');
      submit.setAttribute('aria-disabled', 'true');
    }
  }
  submit.onclick = event => {
    const sent = Date.now();
    const target = nextAlarm(new Date(sent));
    if (!target || demoRide) return event.preventDefault();
    requests.set(session, { key, sent, target });
    sheet.close();
    clearTimeout(hideRequest);
    request.textContent = 'Alarm requested · ' + stamp();
    request.hidden = false;
    hideRequest = setTimeout(() => { request.hidden = true; }, 4000);
  };
  modes.forEach((button, index) => {
    button.setAttribute('aria-pressed', index === 1);
    button.onclick = () => {
      withAlarm = index === 1;
      for (const mode of modes) mode.setAttribute('aria-pressed', mode === button);
      update();
    };
  });
  summary.onclick = () => { details.showModal(); update(); details.scrollTop = 0; };
  sheet.oninput = update;
  sheet.showModal();
  sheet.scrollTop = 0;
  // Refresh at the minute boundary without rebuilding a long list every second.
  let timer;
  function tick() {
    clearTimeout(timer);
    if (document.hidden) return;
    update();
    timer = setTimeout(tick, 60000 - Date.now() % 60000);
  }
  tick();
  document.addEventListener('visibilitychange', tick);
  positionEvents.addEventListener('change', update);
  sheet.onclose = () => {
    clearTimeout(timer);
    document.removeEventListener('visibilitychange', tick);
    positionEvents.removeEventListener('change', update);
    sheet.oninput = sheet.onclose = summary.onclick = submit.onclick = null;
    for (const button of [...options, ...modes]) button.onclick = null;
    list.replaceChildren();
  };
}
