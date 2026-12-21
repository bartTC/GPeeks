// Both previews use the same local preferences. A private window can still use them in memory.
const companionSettings = (() => {
  const prefix = 'gpeeks.companion.';
  const distances = {
    trackLimitMeters: [100, 250, 500],
    arrivalRadiusMeters: [50, 100, 250, 500],
    breakRadiusMeters: [50, 100, 250, 500],
    departureBufferMeters: [25, 50, 100, 250],
  };
  const defaults = {
    trackLimitMeters: 100, arrivalRadiusMeters: 100, breakRadiusMeters: 100, departureBufferMeters: 50,
  };
  const values = {...defaults};

  function store(key, value) {
    try { localStorage.setItem(prefix + key, String(value)); } catch {}
  }

  const section = document.querySelector('.distance-settings');
  section.innerHTML = `
    <div class="distance-title">Track distance limit</div>
    <div class="track-options" role="group" aria-label="Track distance limit"></div>
    <div class="distance-help">Beyond this limit, show straight-line distances.</div>
    <div class="distance-rows"></div>
    <div class="distance-help" aria-live="polite" data-departure></div>
    <button class="restore-distances" type="button">Reset distances</button>`;
  const trackOptions = section.querySelector('.track-options');
  const controls = new Map();
  for (const [key, label] of [
    ['arrivalRadiusMeters', 'Arrival radius'],
    ['breakRadiusMeters', 'Break radius'],
    ['departureBufferMeters', 'Departure buffer'],
  ]) {
    const row = document.createElement('label');
    row.textContent = label;
    const select = document.createElement('select');
    select.name = key;
    for (const metres of distances[key]) {
      const sign = key === 'departureBufferMeters' ? '+' : '';
      select.add(new Option(sign + metres + ' m', metres));
    }
    select.onchange = () => apply({[key]: Number(select.value)});
    controls.set(key, select);
    row.append(select);
    section.querySelector('.distance-rows').append(row);
  }
  for (const metres of distances.trackLimitMeters) {
    const button = document.createElement('button');
    button.type = 'button';
    button.dataset.limit = metres;
    button.textContent = metres + ' m';
    button.onclick = () => apply({trackLimitMeters: metres});
    trackOptions.append(button);
  }
  section.querySelector('.restore-distances').onclick = () => apply(defaults);

  function render() {
    for (const [key, select] of controls) select.value = values[key];
    for (const button of trackOptions.children) {
      button.setAttribute('aria-pressed', String(Number(button.dataset.limit) === values.trackLimitMeters));
    }
    const waypoint = values.arrivalRadiusMeters + values.departureBufferMeters;
    const stop = values.breakRadiusMeters + values.departureBufferMeters;
    section.querySelector('[data-departure]').textContent = waypoint === stop
      ? 'Move past ' + waypoint + ' m along the next leg to leave a waypoint or break.'
      : 'Leave after riding past ' + waypoint + ' m at regular waypoints and ' + stop + ' m at planned breaks.';
  }
  function apply(changes) {
    Object.assign(values, changes);
    for (const [key, value] of Object.entries(changes)) store(key, value);
    render();
    section.dispatchEvent(new CustomEvent('distanceschange', {detail: changes}));
  }

  function load() {
    try {
      for (const [key, options] of Object.entries(distances)) {
        const value = Number(localStorage.getItem(prefix + key));
        values[key] = options.includes(value) ? value : defaults[key];
      }
    } catch {}
    render();
  }
  window.addEventListener('storage', event => {
    if (event.key && !event.key.startsWith(prefix)) return;
    if (!event.key || Object.hasOwn(distances, event.key.slice(prefix.length))) {
      load();
      section.dispatchEvent(new CustomEvent('distanceschange', {detail: {}}));
    }
  });
  load();
  return values;
})();
