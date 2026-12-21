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
  const values = {...defaults, breakMinutes: 20};

  function store(key, value) {
    try { localStorage.setItem(prefix + key, String(value)); } catch {}
  }

  // Keep the planned duration exact. Very short breaks need minute steps.
  values.alarmChoices = minutes => {
    if (minutes <= 5) {
      const step = Math.min(2, Math.max(1, minutes - 1));
      return [minutes - step, minutes, minutes + step];
    }
    const step = Math.ceil(minutes * 0.2 / 5) * 5;
    return [Math.ceil((minutes - step) / 5) * 5, minutes, Math.floor((minutes + step) / 5) * 5];
  };
  const preference = document.querySelector('#default-break');
  function showBreak(minutes) {
    values.breakMinutes = minutes >= 5 && minutes <= 120 && minutes % 5 === 0 ? minutes : 20;
    if (!preference) return;
    preference.value = values.breakMinutes;
    document.querySelector('[data-break-preview]').textContent =
      'Without a planned break, suggest ' + values.alarmChoices(values.breakMinutes).join(' / ') + ' min.';
  }
  if (preference) {
    for (let minutes = 5; minutes <= 120; minutes += 5) {
      preference.add(new Option(minutes + ' min', minutes));
    }
    preference.onchange = () => {
      showBreak(Number(preference.value));
      store('breakMinutes', values.breakMinutes);
    };
  }
  try { showBreak(Number(localStorage.getItem(prefix + 'breakMinutes'))); }
  catch { showBreak(20); }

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
    if (!event.key || event.key === prefix + 'breakMinutes') showBreak(Number(event.newValue));
    if (!event.key || Object.hasOwn(distances, event.key.slice(prefix.length))) {
      load();
      section.dispatchEvent(new CustomEvent('distanceschange', {detail: {}}));
    }
  });
  load();
  const help = document.querySelector('[data-shortcut-help]');
  if (help) setupShortcutGuide(help, prefix, store);
  return values;
})();

function setupShortcutGuide(help, prefix, store) {
  const guide = document.createElement('dialog');
  guide.id = 'shortcut-guide';
  guide.setAttribute('aria-labelledby', 'shortcut-heading');
  guide.innerHTML = `
    <header>
      <h2 id="shortcut-heading">GPeeks Alarm</h2>
      <button type="button" aria-label="Close guide" data-guide-close>✕</button>
    </header>
    <div class="guide-body">
      <p>Already set up? Tap Edit in Shortcuts. In Create Alarm, set the label to <strong>GPeeks</strong>. After it, add <strong>Open Tab</strong> from Clock and select <strong>Alarms</strong>.</p>
      <a href="shortcuts://open-shortcut?name=GPeeks%20Alarm">Open existing shortcut ↗</a>
      <h3>Create with Apple Intelligence</h3>
      <p>On iOS 27 or later, copy the prompt, tap Create shortcut and paste it into “Describe a Shortcut”.</p>
      <div class="prompt-card">
        <textarea readonly aria-label="Shortcut prompt" rows="1" spellcheck="false">Name this shortcut GPeeks Alarm. Read a local 24-hour time (HH:mm) from Shortcut Input as text. Convert it to a date and create one new, non-repeating alarm labeled “GPeeks” in Clock for that time. Keep existing alarms. Finally, use the Clock action Open Tab with Alarms selected. If the input is missing or invalid, stop before creating an alarm.</textarea>
        <button type="button" data-copy-prompt>Copy prompt</button>
        <p role="status" data-copy-status></p>
      </div>
      <details>
        <summary>Set up manually</summary>
        <ol>
          <li>Tap Create shortcut. If a description field appears, tap Edit.</li>
          <li>Name it exactly <strong>GPeeks Alarm</strong>.</li>
          <li>Add <strong>Get Dates from Input</strong> with <strong>Shortcut Input</strong> as its input.</li>
          <li>Add <strong>Create Alarm</strong> from Clock. Use the date from the previous action as the time. Label it <strong>GPeeks</strong> and leave Repeat off.</li>
          <li>Add <strong>Open Tab</strong> from Clock, choose <strong>Alarms</strong> and save.</li>
        </ol>
      </details>
      <a href="shortcuts://create-shortcut">Create shortcut ↗</a>
      <p>Check the name is exactly <strong>GPeeks Alarm</strong> and the time comes from Shortcut Input. Save, then return here. After a test, check the time and switch next to GPeeks in Clock.</p>
      <button type="button" data-guide-confirm>I’ve set it up</button>
      <button type="button" data-guide-reset>Forget setup confirmation</button>
    </div>`;
  document.body.append(guide);
  const prompt = guide.querySelector('textarea');
  const copyStatus = guide.querySelector('[data-copy-status]');
  guide.querySelector('[data-copy-prompt]').onclick = async () => {
    let copied = false;
    try {
      if (navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(prompt.value);
        copied = true;
      } else {
        // The phone preview may be served over plain HTTP on the local network.
        prompt.focus();
        prompt.select();
        copied = document.execCommand('copy');
      }
    } catch { /* Leave the text available for manual copying. */ }
    if (copied) {
      prompt.blur();
      copyStatus.textContent = 'Copied. Paste into Shortcuts.';
    } else {
      prompt.focus();
      prompt.select();
      copyStatus.textContent = 'Touch and hold the text above, then choose Copy.';
    }
  };
  const status = document.querySelector('[data-shortcut-status]');
  let confirmed = false;
  function showConfirmation() {
    status.textContent = confirmed ? 'Marked ready' : 'Set up';
    guide.querySelector('[data-guide-confirm]').textContent = confirmed ? 'Done' : 'I’ve set it up';
    guide.querySelector('[data-guide-reset]').hidden = !confirmed;
  }
  help.onclick = () => {
    showConfirmation();
    copyStatus.textContent = '';
    guide.showModal();
    prompt.style.height = 'auto';
    prompt.style.height = prompt.scrollHeight + 'px';
    guide.scrollTop = 0;
  };
  guide.querySelector('[data-guide-close]').onclick = () => guide.close();
  guide.querySelector('[data-guide-confirm]').onclick = () => {
    confirmed = true;
    store('shortcutConfirmed', true);
    showConfirmation();
    guide.close();
  };
  guide.querySelector('[data-guide-reset]').onclick = () => {
    confirmed = false;
    store('shortcutConfirmed', false);
    showConfirmation();
  };
  try { confirmed = localStorage.getItem(prefix + 'shortcutConfirmed') === 'true'; } catch {}
  showConfirmation();
  window.addEventListener('storage', event => {
    if (!event.key || event.key === prefix + 'shortcutConfirmed') {
      confirmed = event.newValue === 'true';
      showConfirmation();
    }
  });
}
