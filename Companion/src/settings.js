import { preferences } from '#ride-runtime';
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
    if (!preferences) return limits;
    const saved = JSON.parse(preferences.getItem(key));
    for (const [name, options] of Object.entries(choices)) {
      if (options.includes(saved?.[name])) limits[name] = saved[name];
    }
  } catch { /* Settings also work in memory. */ }
  return limits;
}

export let limits = readLimits();

export function setupLimits(onChange) {
  const section = document.querySelector('#distances');
  const selects = section.querySelectorAll('select');
  for (const select of selects) {
    const sign = select.name === 'departureBufferMeters' ? '+' : '';
    for (const n of choices[select.name]) select.add(new Option(sign + n + ' m', n));
    select.onchange = () => {
      apply({ ...limits, [select.name]: Number(select.value) });
      if (select.name === 'trackLimitMeters') section.closest('.limits-only')?.close();
    };
  }
  function display() {
    for (const select of selects) select.value = limits[select.name];
    const { trackLimitMeters, arrivalRadiusMeters, breakRadiusMeters, departureBufferMeters, maxAccuracy } = limits;
    const waypoint = arrivalRadiusMeters + departureBufferMeters;
    const stop = breakRadiusMeters + departureBufferMeters;
    section.querySelector('#track-help').textContent =
      `More than ${trackLimitMeters} m from the route? You’ll see “Off track” and only the straight-line distance to your next waypoint.`;
    section.querySelector('#arrival-help').textContent =
      `The timeline marks a waypoint as reached when you’re within ${arrivalRadiusMeters} m of it.`;
    section.querySelector('#break-help').textContent =
      `Your planned break appears when you’re within ${breakRadiusMeters} m of the stop.`;
    section.querySelector('#departure-help').textContent =
      `Ride an extra ${departureBufferMeters} m beyond the radius to start the next leg. ` +
      (waypoint === stop ? `That’s ${waypoint} m past the waypoint or stop.` :
        `That’s ${waypoint} m past a waypoint or ${stop} m past a planned stop.`);
    section.querySelector('#accuracy-help').textContent =
      `If GPS could be off by more than ${maxAccuracy} m, you’ll see your last reliable position.`;
  }
  function apply(next) {
    limits = next;
    try { preferences?.setItem(key, JSON.stringify(limits)); } catch { /* Memory only. */ }
    display();
    onChange(limits);
  }
  section.querySelector('#reset-distances').onclick = () => apply({ ...defaultLimits });
  if (preferences) window.addEventListener('storage', event => {
    if (event.key !== key && event.key !== null) return;
    limits = readLimits();
    display();
    onChange(limits);
  });
  display();
}
