import { currentPosition, liveEnabled, positionEvents } from './location.js';
import { offsetMinutes, duration, showDetails } from './map.js';
import { sectionStats } from './track.js';
import { paintDaylight } from './daylight.js';

const find = selector => document.querySelector(selector);
const view = find('#ride-timeline');
const track = find('#timeline-track');
const active = find('#leg-focus');
const here = find('#here');
const rider = find('#rider');
const jump = find('#find-me');
const pace = find('#pace');
const speedSheet = find('#speed-sheet');
const input = speedSheet.querySelector('input');
const km = m => (m / 1000).toFixed(1);
const distance = m => m < 1000 ? Math.round(m) + ' m' : km(m) + ' km';
const margin = s => duration(Math.abs(s)) + (s < 0 ? ' late' : ' margin');
const now = () => Date.now() / 1000;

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
    row.querySelector('strong').textContent = point.name;
    row.querySelector('.note').textContent = point.note ?? '';
    if (point === start || point === finish) row.classList.add('endpoint', point.id);
    let pause;
    if (point.stop && point !== finish) {
      pause = document.createElement('div');
      pause.className = 'break-row';
      pause.innerHTML = '<div><span></span><small></small></div>';
      pause.querySelector('span').textContent = 'Break · ' + duration(point.stop);
    }
    const metres = index ? point.distance - list[index - 1].distance : 0;
    const leg = document.createElement('span');
    leg.className = 'leg';
    return { point, row, pin, pause, leg, metres, id: point.id, timingId: point === finish ? destination?.id : null };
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
  const [less, more] = form.querySelectorAll('.speed-picker button');
  const value = () => Number(input.value.replace(',', '.'));
  const valid = () => /^\d{1,2}([.,][05])?$/.test(input.value) && value() > 0;
  function preview() {
    const result = valid() ? projection(session, value()) : null;
    const show = row => row.arrival == null ? duration(row.elapsed) : time(row.arrival);
    form.querySelector('button[type=submit]').disabled = !result;
    const output = form.querySelector('output');
    if (!result) {
      output.textContent = 'Choose a speed from 0.5 to 99.5 in steps of 0.5 km/h.';
      return;
    }
    const before = projection(session);
    const delta = before ? Math.round((result.finish.elapsed - before.finish.elapsed) / 60) : 0;
    const difference = delta ? ' · ' + Math.abs(delta) + ' min ' + (delta > 0 ? 'later' : 'earlier') : '';
    output.textContent = 'Next waypoint · ' + show(result.next) +
      '\nPlanned stops · ' + duration(result.finish.stops + result.wait) +
      '\nFinish · ' + show(result.finish) + difference;
  }
  function step(delta) {
    input.value = Math.max(.5, Math.min(99.5, Math.round((value() || 0) * 2) / 2 + delta));
    preview();
  }
  input.value = Math.min(99.5, Math.max(.5, Math.round((current || 25) * 2) / 2));
  input.oninput = preview;
  less.onclick = () => step(-.5);
  more.onclick = () => step(.5);
  form.onsubmit = event => {
    event.preventDefault();
    if (!valid()) return;
    const distance = currentPosition.state.distance ?? 0;
    if (distance < session.ride.totalDistance) session.applySpeed(value(), { distance, now: now() });
    speedSheet.close();
    refresh();
  };
  preview();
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
  find('#timeline-location').onclick = () => find('#location').click();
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
      leg.textContent = km(metres) + (target ? ' km' : '');
      leg.classList.toggle('current', target);
    }
    active.classList.toggle('resting', resting);
  }

  function updateRows(index, forecast, state, rough, stationary) {
    const future = times(forecast);
    for (const [i, item] of rows.entries()) {
      const { point, row, pin, pause, id, timingId } = item;
      const passed = i < index;
      const target = i === index;
      const key = timingId && !ride.settings?.cutoff ? timingId : id;
      const predicted = future.get(key);
      const timing = item.timing = predicted ?? plan.get(key);
      const label = target ? state.status === 'finished' ? 'Arrived' : stationary ? 'You are here' : 'Up next' : '';
      text(row.querySelector('.eyebrow'), label);
      text(pin.firstElementChild, (passed && state.distance != null) || (target && stationary) ? '✓'
        : point.cutoff || point.kind === 'checkpoint' || id === 'finish' ? '⚑' : '●');
      const approx = predicted ? rough : '';
      let arrival = '';
      if (i === 0) arrival = start ? time(Date.parse(start) / 1000) : '';
      else if (timing?.arrival != null) {
        const planned = passed || !predicted || state.distance == null;
        arrival = (planned ? 'Plan ' : 'Arrival ' + approx) + time(timing.arrival);
      } else if (timing) arrival = duration(timing.elapsed) + ' from start';
      if (target && stationary) arrival = '';
      if (passed && state.distance != null) {
        arrival = distance(state.distance - point.distance) + ' ago' + (arrival ? ' · ' + arrival : '');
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
    pace.textContent = speed ? Number(speed.toFixed(1)) + ' km/h' : 'Set speed';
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
    const location = find('#timeline-location');
    location.hidden = liveEnabled() || done || !navigator.geolocation;
    const liveIssue = !['on-track', 'off-track', 'finished'].includes(state.status);
    let message = '';
    if (liveIssue && !find('#position').hidden) message = find('#position').textContent;
    else if (!done && !liveEnabled()) message = planned ? 'Live location off' : 'Last known position';
    if (resting && forecast?.critical?.margin < 1200) {
      const critical = rows.find(item => item.id === forecast.critical.id || item.timingId === forecast.critical.id);
      if (critical) message = [message, critical.point.name + ' · ' + margin(forecast.critical.margin)]
        .filter(Boolean).join(' · ');
    }
    text(warning, message);
    text(tag, off ? 'Off track' : done ? 'Finish' : resting ? 'Planned break' :
      state.at ? 'Waypoint' : planned ? 'Route plan' : 'To waypoint');
    text(big, done ? 'Finished!' : resting ? duration(point.stop) :
      !off && state.at ? 'Reached' : distance(remaining) + (off || planned ? '' : ' left'));
    if (off) {
      const direct = document.createElement('span');
      direct.textContent = ' direct';
      big.append(direct);
    }
    text(gain, '');
    if (off) {
      text(info, Math.round(state.offset) + ' m from track');
      text(gain, 'Times are approximate');
    } else if (done) text(info, km(ride.totalDistance) + ' km');
    else if (state.at) text(info, 'Next · ' + (rows[index + 1]?.point.name ?? 'Finish'));
    else {
      const seconds = timing?.elapsed;
      text(estimate, seconds == null ? 'Set average speed for an estimate' : 'About ' + duration(Math.ceil(seconds / 60) * 60));
      if (speed) {
        const average = document.createElement('b');
        average.textContent = 'Ø ' + Number(speed.toFixed(1)) + ' km/h';
        estimate.append(' at ', average);
      }
      const stats = sectionStats(ride.points, state.distance ?? 0, point.distance);
      if (stats.hasElevation) text(gain, Math.round(stats.ascent) + ' m gain');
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

  function layout(index, state, resting, follow, anchor, transition) {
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
    const safeY = resting ? top(here) + here.offsetHeight / 2 : Math.max(upper + 44, Math.min(lower - 44, y));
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
    if (ride.settings?.dayNight !== false && state.status !== 'finished') {
      // The time of a past visit is unknown after a gap. Do not join the
      // original planned start to a live fix that may be days later.
      if (state.distance != null) {
        samples.push({ time: now(), distance: state.distance, y });
      } else if (start) {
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
    active.classList.toggle('off', off);
    const rough = result?.approximate ? '≈ ' : '';
    updateRows(index, result, state, rough, done || !!state.at && !off);
    updateHere(index, result, state, off, done, resting);
    updateTrip(result, state, rough);
    layout(index, state, resting, follow, anchor, follow && previousIndex != null && previousIndex !== index);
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
  const tick = setInterval(() => {
    if (currentPosition.state.distance != null && currentPosition.state.status !== 'finished') schedule();
  }, 15000);
  document.addEventListener('visibilitychange', schedule);
  positionEvents.addEventListener('change', schedule);
  view.onclose = () => {
    clearInterval(tick);
    resize.disconnect();
    clip.disconnect();
    cancelAnimationFrame(frame);
    document.removeEventListener('visibilitychange', schedule);
    positionEvents.removeEventListener('change', schedule);
    track.onscroll = null;
    // Release the loaded GPX and its rows when a different ride replaces it.
    view.onclose = null;
    for (const button of view.querySelectorAll('button')) button.onclick = null;
    for (const button of speedSheet.querySelectorAll('.speed-picker button')) button.onclick = null;
    input.oninput = null;
    speedSheet.querySelector('form').onsubmit = null;
    for (const selector of ['#passed', '#upcoming', '#leg-labels', '#daylight']) find(selector).replaceChildren();
    active.replaceChildren(here);
  };
}
