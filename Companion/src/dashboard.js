import { preferences } from '#ride-runtime';
import { integer, km } from './numbers.js';
import { openTimeline } from './timeline.js';
import { setRideMap, setMapTheme } from './map.js';

const find = selector => document.querySelector(selector);

export function setupAppearance() {
  const key = 'gpeeks-companion:appearance';
  const system = matchMedia('(prefers-color-scheme: dark)');
  const options = find('#appearance');
  let choice;
  try { choice = preferences?.getItem(key); } catch { /* Use the system default. */ }
  for (const radio of options.elements) {
    if (radio.value === choice) radio.checked = true;
  }
  function apply() {
    const mode = options.querySelector(':checked').value;
    const theme = mode === 'system' ? (system.matches ? 'dark' : 'light') : mode;
    document.documentElement.dataset.theme = theme;
    find('meta[name="theme-color"]').content = theme === 'dark' ? '#12342f' : '#e2f5ee';
    setMapTheme(theme);
  }
  options.onchange = event => {
    apply();
    try { preferences?.setItem(key, event.target.value); } catch { /* Keep it for this window. */ }
  };
  system.addEventListener('change', apply);
  apply();
}

function metric(selector, value, unit) {
  const label = document.createElement('small');
  label.textContent = ' ' + unit;
  find(selector).replaceChildren(value, label);
}

// Sample by distance, keeping the drawing bounded even for large GPX files.
function drawProfile(ride) {
  const chart = find('#profile');
  const [fill, line] = chart.querySelectorAll('path');
  const range = ride.maxElevation - ride.minElevation;
  const strokes = [], areas = [];
  if (ride.hasElevation && ride.totalDistance > 0) {
    for (const segment of ride.segments) {
      let first, last;
      const path = [];
      for (const point of segment) {
        if (point.elevation === null) continue;
        const x = Math.round(point.distance / ride.totalDistance * 640) / 2;
        if (x === last) continue;
        const y = range ? 64 - 58 * (point.elevation - ride.minElevation) / range : 35;
        first ??= x;
        last = x;
        path.push(x + ' ' + y.toFixed(1));
      }
      if (path.length < 2) continue;
      const stroke = 'M' + path.join('L');
      strokes.push(stroke);
      areas.push(stroke + 'V70H' + first + 'Z');
    }
  }
  chart.toggleAttribute('hidden', !strokes.length);
  fill.setAttribute('d', areas.join(''));
  line.setAttribute('d', strokes.join(''));
}

export function showRide(session) {
  const ride = session.ride;
  const { filename, points, kind, waypoints, settings } = ride;
  find('.welcome').hidden = true;
  find('#dashboard').hidden = false;
  find('#ride-title').textContent = ride.name || filename;
  const start = settings?.start;
  find('#ride-date').hidden = !start;
  if (start) {
    // Use the date and clock in the plan's own offset, even when travelling.
    const date = new Date(start.slice(0, 10)).toLocaleDateString('en-GB', {
      weekday: 'short', day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC'
    });
    const time = find('#ride-date time');
    time.dateTime = start;
    time.textContent = date + ' · ' + start.slice(11, 16);
  }
  metric('#distance', km(ride.totalDistance), 'km');
  if (ride.hasElevation) metric('#ascent', integer(ride.ascent), 'm');
  else find('#ascent').textContent = '—';
  drawProfile(ride);

  find('#ride-location').prepend(find('#location'));
  const hidden = waypoints.filter(point => point.hidden).length;
  find('#route strong').textContent = filename;
  find('#route span').textContent =
    integer(points.length) + ' ' + kind + ' points · ' + integer(waypoints.length) +
    (waypoints.length === 1 ? ' waypoint' : ' waypoints') + (hidden ? ' (' + integer(hidden) + ' hidden)' : '');
  find('#route').hidden = false;
  setRideMap(session);
  find('#timeline').onclick = () => openTimeline(session);
}
