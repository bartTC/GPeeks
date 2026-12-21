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
  let confirmed = false;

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

  const guide = document.createElement('dialog');
  guide.id = 'shortcut-guide';
  guide.setAttribute('aria-labelledby', 'shortcut-heading');
  guide.innerHTML = `
    <header>
      <h2 id="shortcut-heading">GPeeks Alarm</h2>
      <button type="button" aria-label="Close guide" data-guide-close>✕</button>
    </header>
    <div class="guide-body">
      <p>GPeeks can’t check your iPhone for shortcuts. Open Shortcuts to check for GPeeks Alarm.</p>
      <a href="shortcuts://open-shortcut?name=GPeeks%20Alarm">Open existing shortcut ↗</a>
      <p>This opens GPeeks Alarm in Shortcuts without running it. If it’s missing, follow these steps.</p>
      <ol>
        <li>Create a shortcut named exactly <strong>GPeeks Alarm</strong>.</li>
        <li>Add <strong>Get Dates from Input</strong>. Select <strong>Shortcut Input</strong> as its input. GPeeks sends a time such as 20:29.</li>
        <li>Add <strong>Create Alarm</strong> from Clock. Set the time to the date from the previous action. Leave Repeat off and save.</li>
      </ol>
      <a href="shortcuts://create-shortcut">Create shortcut ↗</a>
      <p>Return here to confirm setup. After your first alarm, verify the time in Clock.</p>
      <button type="button" data-guide-confirm>I’ve set it up</button>
      <button type="button" data-guide-reset>Forget setup confirmation</button>
    </div>`;
  document.body.append(guide);
  const check = document.querySelector('#use-clock');
  const status = document.querySelector('[data-shortcut-status]');
  let enableAfterSetup = false;
  function showConfirmation() {
    if (status) status.textContent = confirmed ? 'Marked ready' : 'Set up';
    guide.querySelector('[data-guide-confirm]').textContent = enableAfterSetup
      ? 'I’ve set it up · Use device time' : confirmed ? 'Done' : 'I’ve set it up';
    guide.querySelector('[data-guide-reset]').hidden = !confirmed;
  }
  function openGuide(enable = false) {
    enableAfterSetup = enable;
    showConfirmation();
    guide.showModal();
    guide.scrollTop = 0;
  }
  function setDeviceTime(on) {
    if (check && check.checked !== on) {
      check.checked = on;
      check.dispatchEvent(new Event('change'));
    }
  }
  document.querySelector('[data-shortcut-help]').onclick = () => openGuide();
  if (check) check.addEventListener('click', event => {
    if (check.checked && !confirmed) {
      event.preventDefault();
      openGuide(true);
    }
  });
  guide.querySelector('[data-guide-close]').onclick = () => guide.close();
  guide.querySelector('[data-guide-confirm]').onclick = () => {
    confirmed = true;
    store('shortcutConfirmed', true);
    if (enableAfterSetup) setDeviceTime(true);
    showConfirmation();
    guide.close();
  };
  guide.querySelector('[data-guide-reset]').onclick = () => {
    confirmed = false;
    store('shortcutConfirmed', false);
    setDeviceTime(false);
    showConfirmation();
  };

  function load() {
    try {
      for (const [key, options] of Object.entries(distances)) {
        const value = Number(localStorage.getItem(prefix + key));
        values[key] = options.includes(value) ? value : defaults[key];
      }
      confirmed = localStorage.getItem(prefix + 'shortcutConfirmed') === 'true';
    } catch {}
    render();
    showConfirmation();
  }
  window.addEventListener('storage', event => {
    if (event.key && !event.key.startsWith(prefix)) return;
    if (!event.key || event.key === prefix + 'shortcutConfirmed') {
      confirmed = event.newValue === 'true';
      if (!confirmed) setDeviceTime(false);
      showConfirmation();
    }
    if (!event.key || Object.hasOwn(distances, event.key.slice(prefix.length))) {
      load();
      section.dispatchEvent(new CustomEvent('distanceschange', {detail: {}}));
    }
  });
  load();
  return values;
})();
