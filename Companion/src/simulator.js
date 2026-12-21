import controls from './simulator.html?raw';
import './simulator.css';
import { lowerBound } from './track.js';
import { km, speedText } from './numbers.js';

// Interpolate only inside a segment. Two ends of a gap share the same distance.
function coordinates(points, distance, off) {
  const end = lowerBound(points, distance);
  const a = points[Math.max(0, end - 1)], b = points[end];
  const fraction = (distance - a.distance) / (b.distance - a.distance || 1);
  const dLon = (b.lon - a.lon + 540) % 360 - 180;
  const latitude = a.lat + (b.lat - a.lat) * fraction;
  const longitude = a.lon + dLon * fraction;
  const scale = Math.max(.001, Math.cos(latitude * Math.PI / 180));
  const angle = Math.atan2(dLon * scale, b.lat - a.lat);
  // Move a kilometre to the right of the direction of travel.
  const shift = off ? 1000 / 111195 : 0;
  return {
    latitude: Math.max(-90, Math.min(90, latitude - shift * Math.sin(angle))),
    longitude: (longitude + shift * Math.cos(angle) / scale + 540) % 360 - 180,
    heading: (angle * 180 / Math.PI + 360) % 360
  };
}

function floatingControls(layer, toggle, panel) {
  let drag, moved = false;
  const clamp = (value, limit) => Math.max(0, Math.min(limit, value));
  const place = (node, x, y) => {
    node.style.left = clamp(x, layer.clientWidth - node.offsetWidth) + 'px';
    node.style.top = clamp(y, layer.clientHeight - node.offsetHeight) + 'px';
  };
  function layout() {
    if (!layer.clientWidth) return;
    if (toggle.style.left) place(toggle, toggle.offsetLeft, toggle.offsetTop);
    if (panel.hidden) return;
    const y = toggle.offsetTop < layer.clientHeight / 2
      ? toggle.offsetTop + toggle.offsetHeight + 8 : toggle.offsetTop - panel.offsetHeight - 8;
    place(panel, toggle.offsetLeft + toggle.offsetWidth - panel.offsetWidth, y);
  }
  function show(open) {
    panel.hidden = !open;
    toggle.setAttribute('aria-expanded', String(open));
    layout();
  }
  toggle.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button !== 0) return;
    moved = false;
    drag = { x: event.clientX, y: event.clientY, left: toggle.offsetLeft, top: toggle.offsetTop };
    toggle.setPointerCapture(event.pointerId);
  });
  toggle.addEventListener('pointermove', event => {
    if (!drag || !event.isPrimary) return;
    const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
    if (!moved && Math.hypot(dx, dy) < 6) return;
    moved = true;
    place(toggle, drag.left + dx, drag.top + dy);
    layout();
  });
  toggle.addEventListener('keydown', event => {
    const direction = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[event.key];
    if (!direction) return;
    event.preventDefault();
    place(toggle, toggle.offsetLeft + direction[0] * 24, toggle.offsetTop + direction[1] * 24);
    layout();
  });
  toggle.addEventListener('lostpointercapture', () => { drag = null; });
  toggle.addEventListener('click', event => {
    if (!moved || !event.detail) show(panel.hidden);
  });
  layer.querySelector('#sim-close').addEventListener('click', () => {
    show(false);
    toggle.focus();
  });
  const resize = new ResizeObserver(layout);
  resize.observe(layer);
  resize.observe(panel);
  return show;
}

export function simulator(source, resetClock) {
  const view = document.querySelector('#ride-timeline');
  view.insertAdjacentHTML('beforeend', controls);
  const get = name => view.querySelector('#sim-' + name);
  const toggle = get('toggle'), play = get('play'), next = get('next'), rate = get('rate');
  const range = get('distance'), signal = get('signal'), accuracy = get('accuracy');
  const show = floatingControls(get('layer'), toggle, get('panel'));
  let session, sample, restart, distance, timer, pace;

  function updatePace() {
    pace = session.forecast({ distance, now: source.now() })?.speed ?? 25;
    get('speed').textContent = speedText(pace) + ' km/h';
  }
  function pause() {
    clearInterval(timer);
    timer = null;
    toggle.classList.remove('playing');
    play.textContent = 'Play';
  }
  function display() {
    const total = session.ride.totalDistance;
    range.value = distance;
    range.setAttribute('aria-valuetext', km(distance) + ' km');
    get('km').textContent = km(distance) + ' / ' + km(total) + ' km';
    play.disabled = next.disabled = distance >= total;
    accuracy.disabled = signal.value === 'lost';
    if (play.disabled) pause();
  }
  function emit() {
    updatePace();
    if (signal.value === 'lost') source.fail();
    else source.fix({
      ...coordinates(session.ride.points, distance, signal.value === 'off'),
      accuracy: Number(accuracy.value), speed: pace / 3.6
    });
    display();
  }
  function seek(value) {
    const backwards = value < distance;
    distance = Math.min(value, session.ride.totalDistance);
    // The real tracker never un-passes a waypoint and stops watching at finish.
    if (backwards) restart();
    emit();
  }
  function reset() {
    pause();
    const ride = session.ride;
    resetClock(ride, sample);
    session.speedChanges.length = 0;
    distance = sample ? Math.max(0, (ride.waypoints.find(p => p.stop && !p.hidden)?.distance ?? 0) - 10000) : 0;
    range.max = ride.totalDistance;
    signal.value = 'track';
    accuracy.value = '6';
    rate.value = '60';
    restart();
    emit();
  }
  play.addEventListener('click', () => {
    if (timer) return pause();
    let last = performance.now();
    toggle.classList.add('playing');
    play.textContent = 'Pause';
    timer = setInterval(() => {
      const now = performance.now();
      const elapsed = Math.min((now - last) / 1000, 1) * Number(rate.value);
      last = now;
      const remaining = (session.ride.totalDistance - distance) * 3.6 / pace;
      source.advance(Math.min(elapsed, remaining));
      seek(elapsed >= remaining ? session.ride.totalDistance : distance + elapsed * pace / 3.6);
    }, 120);
  });
  range.addEventListener('input', () => { pause(); seek(range.valueAsNumber); });
  next.addEventListener('click', () => {
    pause();
    const leg = session.ride.legs.find(leg => leg.to > distance + .01);
    seek(leg?.to ?? session.ride.totalDistance);
  });
  signal.addEventListener('change', emit);
  accuracy.addEventListener('change', emit);
  get('reset').addEventListener('click', reset);
  view.addEventListener('close', () => { pause(); show(false); });
  view.addEventListener('cancel', event => {
    if (get('panel').hidden) return;
    event.preventDefault();
    show(false);
  });
  document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
  document.querySelector('#speed-sheet').addEventListener('close', updatePace);

  return (rideSession, isSample, restartPosition) => {
    session = rideSession;
    sample = isSample;
    restart = restartPosition;
    reset();
  };
}
