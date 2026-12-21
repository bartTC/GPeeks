import { clock } from '#ride-runtime';
import { distanceText, integer, km, speedText } from './numbers.js';
import { currentPosition, positionEvents } from './location.js';
import { offsetMinutes, duration, showDetails } from './map.js';
import { waypointGlyph } from './map-symbols.js';
import { sectionStats } from './track.js';
import { paintDaylight } from './daylight.js';
import { openAlarm } from './alarm.js';
import { numberWheel } from './wheel.js';

const find = selector => document.querySelector(selector);
const view = find('#ride-timeline');
const track = find('#timeline-track');
const active = find('#leg-focus');
const here = find('#here');
const rider = find('#rider');
const jump = find('#find-me');
const pace = find('#pace');
const speedSheet = find('#speed-sheet');
const whole = numberWheel(find('#speed-whole'));
const tenths = numberWheel(find('#speed-tenths'), 5);
find('#speed-decimal').textContent = speedText(1.5).slice(1, -1);
const margin = s => duration(Math.abs(s)) + (s < 0 ? ' late' : ' margin');
const now = clock.now;

function text(element, value) {
  if (element.textContent !== value) element.textContent = value;
}

// Off-route waypoints have no place on a distance axis. They remain in the
// map list. Preserve distinct GPX waypoints at the same track position.
function makeRows(ride) {
  const points = ride.waypoints.filter(p => !p.hidden && p.distance !== null);
  const start = { ...ride.points[0], id: 'start', name: 'Start', kind: 'start' };
  const last = points.at(-1);
  const destination = last?.distance === ride.totalDistance ? points.pop() : null;
  const finish = {
    ...ride.points.at(-1), name: 'Finish', kind: 'finish', ...destination,
    cutoff: ride.settings?.cutoff ?? destination?.cutoff, id: 'finish'
  };
  return [start, ...points, finish].map((point, index, list) => {
    const row = find('#waypoint-template').content.firstElementChild.cloneNode(true);
    const pin = row.querySelector('button');
    pin.setAttribute('aria-label', point.name);
    const glyph = point === start ? '●' : point === finish ? '⚑' : waypointGlyph(point.kind);
    pin.firstElementChild.append(glyph);
    row.querySelector('strong').textContent = point.name;
    row.querySelector('.note').textContent = point.note ?? '';
    if (point === start || point === finish) row.classList.add('endpoint', point.id);
    let pause;
    if (point.stop && point !== finish) {
      pause = document.createElement('div');
      pause.className = 'break-row';
      pause.innerHTML = '<div><button type="button" aria-haspopup="dialog"><span></span></button><small></small></div>';
      pause.querySelector('span').textContent = 'Break · ' + duration(point.stop);
    }
    const metres = index ? point.distance - list[index - 1].distance : 0;
    const leg = document.createElement('span');
    leg.className = 'leg';
    return { point, row, pin, glyph, pause, leg, metres, id: point.id, timingId: point === finish ? destination?.id : null };
  });
}

// Until the first fix we show the plan, never a made-up rider location.
function projection(session, speed) {
  if (currentPosition.state.distance != null) return currentPosition.forecast(now(), speed);
  const manual = speed ?? session.speedChanges.at(-1)?.speed;
  return manual ? session.planAtSpeed(manual) : session.plan;
}

function speedDialog(session, current, refresh, time) {
  const form = speedSheet.querySelector('form');
  const value = () => whole.value + tenths.value / 10;
  const initial = Math.min(99.5, Math.max(.5, Math.round((current || 25) * 2) / 2));
  whole.value = Math.floor(initial);
  tenths.value = (initial % 1) * 10;
  form.oninput = () => {
    const result = value() > 0 ? projection(session, value()) : null;
    const show = row => row.arrival == null ? duration(row.elapsed) : time(row.arrival);
    form.querySelector('button[type=submit]').disabled = !result;
    find('#speed-forecast').hidden = !result;
    find('#speed-error').hidden = !!result;
    if (!result) {
      text(find('#speed-error'), 'Choose at least ' + speedText(.5) + ' km/h.');
      return;
    }
    const before = projection(session);
    const delta = before ? Math.round((result.finish.elapsed - before.finish.elapsed) / 60) : 0;
    text(find('#speed-next'), show(result.next));
    text(find('#speed-stops'), duration(result.finish.stops + result.wait));
    text(find('#speed-finish'), show(result.finish));
    text(find('#speed-delta'), delta ? integer(Math.abs(delta)) + ' min ' + (delta > 0 ? 'later' : 'earlier') : '');
  };
  form.onsubmit = event => {
    event.preventDefault();
    if (!value()) return;
    const distance = currentPosition.state.distance ?? 0;
    if (distance < session.ride.totalDistance) session.applySpeed(value(), { distance, now: now() });
    speedSheet.close();
    refresh();
  };
  form.oninput();
  speedSheet.showModal();
}

function times(result) {
  if (!result) return new Map();
  const map = new Map(result.waypoints.map(row => [row.id, row]));
  map.set('finish', result.finish);
  return map;
}

export function openTimeline(session) {
  const { ride } = session;
  const rows = makeRows(ride);
  const start = ride.settings?.start;
  const shift = offsetMinutes(start);
  const minutes = t => Math.round(t / 60) + (start ? shift : -new Date(t * 1000).getTimezoneOffset());
  let day;
  const time = seconds => {
    const m = minutes(seconds);
    const days = Math.floor(m / 1440) - day;
    const stamp = new Date(m * 60000).toISOString().slice(11, 16);
    return stamp + (days && Math.abs(days) < 100 ? (days > 0 ? ' +' : ' ') + days : '');
  };
  const alarm = stop => openAlarm(session, stop, () => projection(session), time);
  find('#alarm-open').onclick = () => alarm(currentPosition.state.at);
  find('#break-alarm').onclick = () => alarm(currentPosition.state.at);
  const plan = times(session.plan);
  const tripDistance = find('#trip-distance'), tripTime = find('#trip-time');
  const filename = find('#ride-name');
  filename.textContent = ride.filename;
  filename.onclick = () => {
    const sheet = find('#ride-notes');
    sheet.querySelector('strong').textContent = ride.filename;
    sheet.querySelector('p').textContent = ride.notes || 'No ride notes.';
    sheet.showModal();
    sheet.scrollTop = 0;
  };
  rider.onclick = () => {
    const panel = find('#preferences');
    panel.classList.add('limits-only');
    find('#settings-title').textContent = 'Distance settings';
    panel.addEventListener('close', () => {
      panel.classList.remove('limits-only');
      find('#settings-title').textContent = 'Settings';
    }, { once: true });
    panel.showModal();
    panel.scrollTop = 0;
  };
  let distanceLeft = false, timeLeft = false;
  let home = 0, following = true;
  let previousKey, previousIndex;
  const clip = new IntersectionObserver(entries => {
    for (const entry of entries) entry.target.style.opacity = entry.intersectionRatio >= .98 ? 1 : 0;
  }, { root: track, threshold: .98 });
  let frame;
  const plainRows = rows.map(r => r.row);
  for (const item of rows) {
    if (item.metres) clip.observe(item.leg);
    if (item.pause) {
      const button = item.pause.querySelector('button');
      button.setAttribute('aria-label', 'Set alarm for ' + item.point.name + ' · ' + duration(item.point.stop));
      button.onclick = () => alarm(item.point);
    }
    item.pin.onclick = () => showDetails(session, item.point, item.timing);
  }
  find('#leg-labels').replaceChildren(...rows.slice(1).filter(r => r.metres > 0).map(r => r.leg));

  function arrange(index, resting) {
    const ahead = find('#upcoming'), past = find('#passed');
    ahead.replaceChildren();
    past.replaceChildren();
    active.replaceChildren();
    for (let i = rows.length - 1; i >= 0; i--) {
      const { row, pause, leg, metres } = rows[i];
      const target = i === index;
      const parent = i > index ? ahead : i < index - 1 ? past : active;
      row.classList.toggle('target', target);
      row.classList.toggle('previous', i === index - 1);
      if (pause && !(target && resting)) {
        pause.classList.toggle('elapsed', i < index);
        parent.append(pause);
      }
      if (target && resting) parent.append(here);
      parent.append(row);
      if (target && !resting) parent.append(here);
      leg.textContent = target ? km(metres) + ' km' : metres > 10000 ? integer(metres / 1000) : km(metres);
      leg.classList.toggle('current', target);
    }
    active.classList.toggle('resting', resting);
  }

  function updateRows(index, forecast, state, rough, stationary, atStart) {
    const future = times(forecast);
    for (const [i, item] of rows.entries()) {
      const { point, row, pin, pause, id, timingId } = item;
      const passed = i < index && !atStart;
      const target = i === index;
      const key = timingId && !ride.settings?.cutoff ? timingId : id;
      const predicted = future.get(key);
      const timing = item.timing = predicted ?? plan.get(key);
      const label = target ? state.status === 'finished' ? 'Arrived' : stationary ? 'You are here' : 'Up next' : '';
      text(row.querySelector('.eyebrow'), label);
      const reached = (passed && state.distance != null) || (target && stationary);
      if (reached !== !!item.reached) {
        pin.firstElementChild.replaceChildren(reached ? '✓' : item.glyph);
        item.reached = reached;
      }
      const approx = predicted ? rough : '';
      let arrival = '';
      if (i === 0) arrival = start ? time(Date.parse(start) / 1000) : '';
      else if (timing?.arrival != null) {
        const planned = passed || !predicted || state.distance == null;
        arrival = (planned ? 'Plan ' : 'Arrival ' + approx) + time(timing.arrival);
      } else if (timing) arrival = duration(timing.elapsed) + ' from start';
      if (target && stationary) arrival = '';
      if (passed && state.distance != null) {
        arrival = distanceText(state.distance - point.distance) + ' ago' + (arrival ? ' · ' + arrival : '');
      }
      text(row.querySelector('.timing'), arrival);
      text(row.querySelector('.deadline'), point.cutoff
        ? 'Cut-off ' + time(Date.parse(point.cutoff) / 1000) : point.unreadableCutoff ? 'Invalid cut-off' : '');
      const pill = row.querySelector('.margin');
      const buffer = target && stationary && point.cutoff
        ? Date.parse(point.cutoff) / 1000 - state.timestamp : timing?.margin;
      text(pill, !passed && buffer != null ? approx + margin(buffer) : '');
      pill.className = 'margin ' + (buffer == null ? '' : buffer < 0 ? 'late' : buffer < 1200 ? 'tight' : 'ok');
      if (pause) text(pause.querySelector('small'), passed ? 'Planned' :
        timing?.departure != null ? 'Leave ' + approx + time(timing.departure) : '');
    }
  }

  function updateHere(index, forecast, state, off, done, resting) {
    const { point, metres, timing } = rows[index];
    const planned = state.distance == null;
    const remaining = state.remaining ?? metres;
    const speed = session.speedChanges.at(-1)?.speed ?? forecast?.speed;
    pace.hidden = done;
    find('.ride-bar > span').hidden = done;
    pace.textContent = speed ? speedText(speed) + ' km/h' : 'Set speed';
    pace.disabled = done || !ride.totalDistance;
    pace.onclick = () => speedDialog(session, speed, render, time);
    const tag = here.querySelector('.eyebrow');
    const big = here.querySelector('.remaining');
    const estimate = here.querySelector('.estimate');
    const gain = here.querySelector('.gain');
    const editable = !off && !state.at && !done;
    estimate.hidden = !editable;
    const info = here.querySelector('.visit');
    info.hidden = editable;
    estimate.onclick = pace.onclick;
    const warning = here.querySelector('.warning');
    let message = '';
    if (resting && forecast?.critical?.margin < 1200) {
      const critical = rows.find(item => item.id === forecast.critical.id || item.timingId === forecast.critical.id);
      if (critical) message = critical.point.name + ' · ' + margin(forecast.critical.margin);
    }
    text(warning, message);
    find('#break-alarm').hidden = !resting;
    text(tag, off ? 'Off track' : done ? 'Finish' : resting ? 'Planned break' :
      state.at ? 'Waypoint' : planned ? 'Route plan' : 'To waypoint');
    text(big, done ? 'Finished!' : resting ? duration(point.stop) :
      !off && state.at ? 'Reached' : distanceText(remaining) + (off || planned ? '' : ' left'));
    if (off) {
      const direct = document.createElement('span');
      direct.textContent = ' direct';
      big.append(direct);
    }
    text(gain, '');
    if (off) {
      text(info, integer(state.offset) + ' m from track');
      text(gain, 'Times are approximate');
    } else if (done) text(info, km(ride.totalDistance) + ' km');
    else if (state.at) text(info, 'Next · ' + (rows[index + 1]?.point.name ?? 'Finish'));
    else {
      const seconds = timing?.elapsed;
      text(estimate, seconds == null ? 'Set average speed for an estimate' : 'About ' + duration(Math.ceil(seconds / 60) * 60));
      if (speed) {
        const average = document.createElement('b');
        average.textContent = 'Ø ' + speedText(speed) + ' km/h';
        estimate.append(' at ', average);
      }
      const stats = sectionStats(ride.points, state.distance ?? 0, point.distance);
      if (stats.hasElevation) text(gain, integer(stats.ascent) + ' m gain');
    }
    rider.hidden = planned || done || !!state.at && !resting && !off;
  }

  function updateTrip(result, state, rough) {
    const total = ride.totalDistance;
    const ridden = state.distance;
    tripDistance.disabled = ridden == null;
    tripDistance.textContent = ridden == null ? km(total) + ' km' : distanceLeft
      ? km(total - ridden) + ' km left' : km(ridden);
    if (ridden != null && !distanceLeft) {
      const span = document.createElement('span');
      span.textContent = ' of ' + km(total) + ' km';
      tripDistance.append(span);
    }
    const finish = result?.finish;
    tripTime.disabled = finish?.arrival == null;
    tripTime.textContent = !finish ? 'ETA —' : timeLeft || finish.arrival == null
      ? rough + duration(finish.elapsed) + (finish.arrival == null && ridden == null ? ' total' : ' left')
      : 'ETA ' + rough + time(finish.arrival);
  }

  function layout(index, state, resting, atStart, follow, anchor, transition) {
    const origin = track.getBoundingClientRect().top - track.scrollTop;
    const top = node => node.getBoundingClientRect().top - origin;
    const geometry = rows.map(({ pin, pause }, i) => {
      const y = top(pin) + pin.offsetHeight / 2;
      const exit = pause?.isConnected ? top(pause) : i === index && resting ? top(here) : y;
      return { y, exit };
    });
    const target = rows[index];
    const upper = geometry[index].y, lower = geometry[index - 1].exit;
    const progress = target.metres ? Math.min(1, Math.max(0,
      (state.distance - rows[index - 1].point.distance) / target.metres)) : 1;
    const y = lower - (lower - upper) * progress;
    const safeY = atStart ? lower : resting ? top(here) + here.offsetHeight / 2 :
      Math.max(upper + 44, Math.min(lower - 44, y));
    const near = state.status === 'on-track' && !resting && (state.at || (y - upper < 42 && progress > .5));
    if (previousIndex && previousIndex !== index) rows[previousIndex].row.classList.remove('near');
    target.row.classList.toggle('near', !!near);
    rider.classList.toggle('near', !!near);
    rider.style.setProperty('--shift', (safeY - top(here) - 22) + 'px');
    for (let i = 1; i < rows.length; i++) {
      const end = geometry[i - 1];
      const gap = end.exit < end.y ? 10 : 0;
      rows[i].leg.style.top = (geometry[i].y + end.exit + gap) / 2 + 'px';
    }

    const samples = [];
    if (state.status !== 'finished') {
      // The time of a past visit is unknown after a gap. Do not join the
      // original planned start to a live fix that may be days later.
      if (state.distance != null) {
        samples.push({ time: now(), distance: state.distance, y });
      } else if (start && ride.settings.dayNight) {
        samples.push({ time: Date.parse(start) / 1000, distance: 0, y: geometry[0].y });
      }
      for (let i = index; i < rows.length && samples.length; i++) {
        const { timing, point } = rows[i];
        if (i === index && state.at) {
          if (resting && currentPosition.expectedDeparture > samples[0].time) {
            samples.push({ time: currentPosition.expectedDeparture, distance: point.distance, y: geometry[i].exit });
          }
          continue;
        }
        if (timing?.arrival == null || timing.arrival < samples.at(-1).time) continue;
        samples.push({ time: timing.arrival, distance: point.distance, y: geometry[i].y });
        if (point.stop && geometry[i].exit < geometry[i].y) {
          samples.push({ time: timing.departure, distance: point.distance, y: geometry[i].exit });
        }
      }
    }
    const height = top(rows[0].row) + rows[0].row.offsetHeight;
    paintDaylight(find('#daylight'), ride.points, samples, height, t => time(t).slice(0, 5));

    // Stay on the same pair of waypoints until the departure threshold is
    // crossed. Reserve spare height for upcoming points above the active leg.
    const bottom = top(active) + active.offsetHeight;
    const ideal = Math.min(top(active) - 4, bottom - track.clientHeight + 10);
    home = Math.max(0, Math.min(track.scrollHeight - track.clientHeight, Math.round(ideal)));
    if (follow) track.scrollTop = home;
    else if (anchor) track.scrollTop = top(anchor.node) - anchor.offset;
    if (transition && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
      active.animate([{ transform: 'translateY(38px)', opacity: .7 }, { transform: 'none', opacity: 1 }],
        { duration: 420, easing: 'ease-out' });
    }
    scrollStatus();
  }

  function scrollStatus() {
    const delta = home - track.scrollTop;
    following = Math.abs(delta) < 40;
    jump.hidden = following;
    jump.textContent = (delta > 0 ? '↓ ' : '↑ ') + (currentPosition.state.distance == null ? 'Back to start' : 'Find me');
  }

  function render() {
    if (!view.open || document.hidden) return;
    const state = currentPosition.state;
    day = Math.floor(minutes(start && state.distance == null ? Date.parse(start) / 1000 : now()) / 1440);
    const result = projection(session);
    const off = state.status === 'off-track', done = state.status === 'finished';
    const resting = !!state.at?.stop && !off;
    const index = Math.max(1, rows.findIndex(row => row.id === state.target?.id));
    const key = index + '/' + resting;
    const follow = following;
    let anchor;
    if (!follow && previousKey !== key) {
      const edge = track.getBoundingClientRect().top;
      const node = plainRows.findLast(el => el.getBoundingClientRect().bottom > edge);
      if (node) anchor = { node, offset: node.getBoundingClientRect().top - edge };
    }
    if (previousKey !== key) arrange(index, resting);
    // Match the footer precision without rounding the GPS position used for ETAs.
    const atStart = index === 1 && state.distance != null && !state.at && !off && !done &&
      km(state.distance) === km(0);
    active.classList.toggle('at-start', atStart);
    active.classList.toggle('off', off);
    const rough = result?.approximate ? '≈ ' : '';
    updateRows(index, result, state, rough, done || !!state.at && !off, atStart);
    updateHere(index, result, state, off, done, resting);
    updateTrip(result, state, rough);
    layout(index, state, resting, atStart, follow, anchor, follow && previousIndex != null && previousIndex !== index);
    previousIndex = index;
    previousKey = key;
  }

  function schedule() {
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(render);
  }
  tripDistance.onclick = () => { distanceLeft = !distanceLeft; render(); };
  tripTime.onclick = () => { timeLeft = !timeLeft; render(); };
  jump.onclick = () => { track.scrollTop = home; scrollStatus(); };
  track.onscroll = scrollStatus;
  view.showModal();
  render();
  const resize = new ResizeObserver(schedule);
  resize.observe(track);
  const stopTick = clock.onTick(() => {
    if (currentPosition.state.distance != null && currentPosition.state.status !== 'finished') schedule();
  });
  document.addEventListener('visibilitychange', schedule);
  positionEvents.addEventListener('change', schedule);
  view.onclose = () => {
    find('#alarm-request').hidden = true;
    stopTick();
    resize.disconnect();
    clip.disconnect();
    cancelAnimationFrame(frame);
    document.removeEventListener('visibilitychange', schedule);
    positionEvents.removeEventListener('change', schedule);
    track.onscroll = null;
    // Release the loaded GPX and its rows when a different ride replaces it.
    view.onclose = null;
    for (const button of view.querySelectorAll('button')) button.onclick = null;
    speedSheet.querySelector('form').oninput = null;
    speedSheet.querySelector('form').onsubmit = null;
    for (const selector of ['#passed', '#upcoming', '#leg-labels', '#daylight']) find(selector).replaceChildren();
    active.replaceChildren(here);
  };
}
