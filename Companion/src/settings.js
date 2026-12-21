import { defaultLimits } from './position.js';

const key = 'gpeeks-companion:distances';
const choices = {
  trackLimitMeters: [100, 250, 500],
  arrivalRadiusMeters: [50, 100, 250, 500],
  breakRadiusMeters: [50, 100, 250, 500],
  departureBufferMeters: [25, 50, 100, 250],
  maxAccuracy: [25, 50, 100]
};

function readLimits() {
  const limits = { ...defaultLimits };
  try {
    const saved = JSON.parse(localStorage.getItem(key));
    for (const [name, options] of Object.entries(choices)) {
      if (options.includes(saved?.[name])) limits[name] = saved[name];
    }
  } catch { /* Settings also work in memory. */ }
  return limits;
}

export let limits = readLimits();

export function setupLimits(onChange) {
  const section = document.querySelector('#distances');
  const buttons = section.querySelector('.track-options');
  const selects = section.querySelectorAll('select');
  for (const metres of choices.trackLimitMeters) {
    const button = document.createElement('button');
    button.type = 'button';
    button.value = metres;
    button.textContent = metres + ' m';
    button.onclick = () => {
      apply({ ...limits, trackLimitMeters: metres });
      section.closest('.limits-only')?.close();
    };
    buttons.append(button);
  }
  for (const select of selects) {
    const sign = select.name === 'departureBufferMeters' ? '+' : '';
    for (const n of choices[select.name]) select.add(new Option(sign + n + ' m', n));
    select.onchange = () => apply({ ...limits, [select.name]: Number(select.value) });
  }
  function display() {
    for (const button of buttons.children) {
      button.setAttribute('aria-pressed', Number(button.value) === limits.trackLimitMeters);
    }
    for (const select of selects) select.value = limits[select.name];
    const waypoint = limits.arrivalRadiusMeters + limits.departureBufferMeters;
    const stop = limits.breakRadiusMeters + limits.departureBufferMeters;
    section.querySelector('output').textContent = waypoint === stop
      ? 'Ride past ' + waypoint + ' m on the next leg to leave a waypoint or break.'
      : 'Leave after riding past ' + waypoint + ' m at regular waypoints and ' + stop + ' m at planned breaks.';
  }
  function apply(next) {
    limits = next;
    try { localStorage.setItem(key, JSON.stringify(limits)); } catch { /* Memory only. */ }
    display();
    onChange(limits);
  }
  section.querySelector('#reset-distances').onclick = () => apply({ ...defaultLimits });
  window.addEventListener('storage', event => {
    if (event.key !== key && event.key !== null) return;
    limits = readLimits();
    display();
    onChange(limits);
  });
  display();
}
