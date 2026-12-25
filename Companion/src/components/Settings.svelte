<!--
@component
Settings for alarms, appearance, maps, units and live location. Resetting the
ride requires confirmation in a separate dialog.
-->
<script lang="ts">
  import { privacyURL } from '../lib/privacy.ts';
  import { onMount } from 'svelte';
  import { demoRide, preferences } from '#ride-runtime';
  import { ride, resetRide } from '../state/ride.svelte.ts';
  import {
    key,
    choices,
    settings,
    appleMapsKey,
    readAppleMaps,
    storeAppleMaps,
    readLimits,
    storeLimits,
    storeUnits
  } from '../state/settings.svelte.ts';
  import { defaultLimits } from '../lib/position.ts';
  import { metric, imperial } from '../lib/numbers.ts';
  import {
    gpsUI,
    applyLimits,
    refreshLocationUnits
  } from '../state/location.svelte.ts';
  import { setMapTheme, appleMapsToken } from '../lib/map.ts';
  import AlarmSetup from './AlarmSetup.svelte';
  import LocationButton from './LocationButton.svelte';
  import { bottomSheet } from './bottomSheet.ts';

  const demo = __DEMO__;
  const sport = $derived(ride.currentRide?.settings?.sport);
  const activity = $derived(
    ride.currentSession?.activity.toLowerCase() ?? 'ride'
  );
  let guide = $state<AlarmSetup>();
  let setupButton = $state<HTMLButtonElement>();
  let panel: HTMLDialogElement;
  let confirmation: HTMLDialogElement;
  let resetting = $state(false);
  let resetError = $state('');

  async function confirmReset() {
    if (resetting) return;
    resetting = true;
    try {
      resetError = await resetRide();
      if (!resetError) {
        confirmation.close();
        panel.close();
      }
    } finally {
      resetting = false;
    }
  }

  /** Open at the first setting even if the previous visit ended farther down. */
  export function open() {
    panel.showModal();
    panel.scrollTop = 0;
  }

  const alarmKey = 'gpeeks-companion:alarm-minutes';
  const durations = Array.from({ length: 24 }, (_, i) => (i + 1) * 5);
  try {
    const saved = Number(preferences?.getItem(alarmKey));
    if (durations.includes(saved)) settings.alarmMinutes = saved;
  } catch {
    /* Use the default duration. */
  }
  function changeDuration(value: number) {
    settings.alarmMinutes = value;
    try {
      preferences?.setItem(alarmKey, String(value));
    } catch {
      /* Memory only. */
    }
  }

  const themeKey = 'gpeeks-companion:appearance';
  const themes = [
    { value: 'dark', label: 'Dark' },
    { value: 'light', label: 'Light' },
    { value: 'system', label: 'Auto' }
  ];
  const system = matchMedia('(prefers-color-scheme: dark)');
  let choice = $state('system');
  try {
    const saved = preferences?.getItem(themeKey);
    if (saved === 'dark' || saved === 'light') choice = saved;
  } catch {
    /* Use the system default. */
  }

  /** Applies the chosen appearance, or the system's, to the page, its theme colour and the map. */
  function applyTheme() {
    const theme =
      choice === 'system' ? (system.matches ? 'dark' : 'light') : choice;
    document.documentElement.dataset.theme = theme;
    document.querySelector<HTMLMetaElement>(
      'meta[name="theme-color"]'
    )!.content = theme === 'dark' ? '#12342f' : '#e2f5ee';
    setMapTheme(theme);
  }

  function changeTheme(event: Event & { currentTarget: HTMLInputElement }) {
    choice = event.currentTarget.value;
    applyTheme();
    try {
      preferences?.setItem(themeKey, choice);
    } catch {
      /* Memory only. */
    }
  }

  const systems = [
    { value: 'metric', label: 'Metric', units: metric },
    { value: 'imperial', label: 'Imperial', units: imperial }
  ];

  const fields = [
    { id: 'track', name: 'trackLimitMeters', label: 'Track distance limit' },
    { id: 'arrival', name: 'arrivalRadiusMeters', label: 'Waypoint radius' },
    { id: 'accuracy', name: 'maxAccuracy', label: 'GPS accuracy' }
  ] as const;
  const limits = $derived(settings.limits);
  const help = $derived.by(() => {
    const {
      trackLimitMeters,
      arrivalRadiusMeters: radius,
      maxAccuracy
    } = limits;
    const { short } = settings.units;
    return {
      track: `Marks positions more than ${short(trackLimitMeters)} from the route as “Off track”.`,
      arrival: `Marks the next waypoint as “Reached” when you come within ${short(radius)}.`,
      accuracy: `Ignores GPS readings with an estimated error greater than ${short(maxAccuracy)} and keeps the last reliable position.`
    };
  });

  function save(next: typeof defaultLimits) {
    storeLimits(next);
    applyLimits(next);
  }
  /** Honour a change in another window, including revocation and clearing storage. */
  function syncSettings(event: StorageEvent) {
    if (!preferences || event.storageArea !== preferences) return;
    if (event.key === appleMapsKey || event.key === null)
      settings.appleMaps = readAppleMaps();
    if (event.key !== key && event.key !== null) return;
    settings.limits = readLimits();
    applyLimits(settings.limits);
  }
  onMount(() => {
    applyTheme();
    system.addEventListener('change', applyTheme);
    return () => system.removeEventListener('change', applyTheme);
  });
</script>

<svelte:window onstorage={syncSettings} />

<dialog
  id="preferences"
  class="map-sheet"
  aria-labelledby="settings-title"
  bind:this={panel}
  {@attach bottomSheet}
>
  <header>
    <h2 id="settings-title">Settings</h2>
    <button class="round" aria-label="Close settings" data-dismiss>✕</button>
  </header>
  <div class="sheet">
    <section id="alarm-settings">
      {#if !demo}
        <button
          id="alarm-help"
          bind:this={setupButton}
          type="button"
          onclick={() => guide?.open()}
        >
          Alarm shortcut
          <span>{settings.shortcutReady ? 'Marked ready ›' : 'Set up ›'}</span>
        </button>
      {/if}
      <div class="limit-choice">
        <label for="default-break">Default alarm duration</label>
        <select
          id="default-break"
          value={settings.alarmMinutes}
          onchange={(e) => changeDuration(Number(e.currentTarget.value))}
        >
          {#each durations as minutes}
            <option value={minutes}>{minutes} min</option>
          {/each}
        </select>
      </div>
    </section>
    <div
      id="appearance"
      class="segments"
      role="group"
      aria-labelledby="appearance-label"
    >
      <span id="appearance-label">Appearance</span>
      <div>
        {#each themes as { value, label }}
          <label>
            <input
              type="radio"
              name="theme"
              {value}
              checked={choice === value}
              onchange={changeTheme}
            />
            <span class={{ capsule: choice === value }}>{label}</span>
          </label>
        {/each}
      </div>
    </div>
    {#if appleMapsToken()}
      <section id="map-settings">
        <label>
          Apple Maps
          <input
            type="checkbox"
            role="switch"
            aria-describedby="apple-help"
            checked={settings.appleMaps}
            onchange={(event) => storeAppleMaps(event.currentTarget.checked)}
          />
        </label>
        <p id="apple-help"
          >When you open the full map, Apple receives your IP address and
          requests for map areas that may reveal your route.
          <a href={privacyURL} target="_blank" rel="noopener noreferrer"
            >Privacy</a
          ></p
        >
      </section>
    {/if}
    <div id="units" class="segments" role="group" aria-labelledby="units-label">
      <span id="units-label">Units</span>
      <div>
        {#each systems as { value, label, units }}
          {const active = $derived(settings.units.imperial === units.imperial)}
          <label>
            <input
              type="radio"
              name="units"
              {value}
              checked={active}
              onchange={() => {
                storeUnits(units);
                refreshLocationUnits();
              }}
            />
            <span class={{ capsule: active }}>{label}</span>
          </label>
        {/each}
      </div>
    </div>
    <div id="ride-location" hidden={demo}>
      {#if ride.currentSession}<LocationButton />{/if}
      <div
        id="position"
        role="status"
        hidden={!gpsUI.position}
        data-state={gpsUI.position?.status}
      >
        {gpsUI.position?.text}
      </div>
    </div>
    <section id="distances">
      {#each fields as { name, id, label }}
        <div class="limit-choice">
          <span id={id + '-label'}>{label}</span>
          <select
            {name}
            aria-labelledby={id + '-label'}
            aria-describedby={id + '-help'}
            value={limits[name]}
            onchange={(event) =>
              save({ ...limits, [name]: Number(event.currentTarget.value) })
            }
          >
            {#each choices[name] as value}
              <option {value}>{settings.units.short(value)}</option>
            {/each}
          </select>
          <p id={id + '-help'}>{help[id]}</p>
        </div>
      {/each}
      <button
        type="button"
        id="reset-distances"
        onclick={() => save({ ...defaultLimits })}
        >Reset distances</button
      >
    </section>
    {#if ride.currentSession && !demoRide?.replay}
      <button
        id="reset-ride"
        type="button"
        aria-haspopup="dialog"
        onclick={() => {
          resetError = '';
          confirmation.showModal();
          confirmation.focus({ preventScroll: true });
        }}
        >Reset {activity}</button
      >
    {/if}
  </div>
</dialog>

<dialog
  id="ride-reset"
  class="map-sheet"
  bind:this={confirmation}
  aria-labelledby="reset-heading"
  aria-describedby="reset-explanation"
  {@attach resetting ? undefined : bottomSheet}
  oncancel={(event) => {
    if (resetting) event.preventDefault();
  }}
>
  <header>
    <h2 id="reset-heading">Reset {activity}?</h2>
    <button class="round" aria-label="Cancel" disabled={resetting} data-dismiss
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="reset-explanation">
      Clear your progress and return to the start. Your GPX, planned breaks and
      average {sport === 'running' ? 'pace' : 'speed'} stay the same.
    </p>
    {#if !demo}
      <p
        >Enable live location in the timeline when you’re ready to
        {activity}.</p
      >
    {/if}
    {#if resetError}<p role="alert">{resetError}</p>{/if}
    <button
      class="capsule"
      type="button"
      disabled={resetting}
      onclick={confirmReset}
    >
      {resetting ? 'Resetting…' : 'Reset ' + activity}
    </button>
  </div>
</dialog>

{#if !demo}
  <AlarmSetup
    bind:this={guide}
    onenter={() => panel.close()}
    onexit={() => {
      open();
      setupButton?.focus();
    }}
  />
{/if}

<style>
  #map-settings {
    margin-block: 8px;
    padding-bottom: 10px;
    border-block: 1px solid var(--line);
  }
  #map-settings label {
    display: flex;
    align-items: center;
    justify-content: space-between;
    min-height: 44px;
    font-weight: 560;
    cursor: pointer;
  }
  #map-settings input {
    appearance: none;
    width: 48px;
    height: 29px;
    flex: none;
    padding: 3px;
    margin: 0;
    border-radius: 999px;
    background: var(--muted);
    cursor: pointer;
  }
  #map-settings input::before {
    content: '';
    display: block;
    width: 23px;
    height: 23px;
    border-radius: 50%;
    background: white;
  }
  #map-settings input:checked {
    background: var(--blue);
  }
  #map-settings input:checked::before {
    margin-left: auto;
  }
  #map-settings input:focus-visible {
    outline: 3px solid var(--blue);
    outline-offset: 3px;
  }
  #map-settings a {
    color: var(--blue);
    display: inline-flex;
    align-items: center;
    min-height: 44px;
    text-underline-offset: 0.15em;
  }
  #position {
    margin-top: 6px;
    color: var(--orange);
    font-size: var(--text-sm);
    font-weight: 550;
    white-space: pre-line;
  }
  #position[data-state='on-track'],
  #position[data-state='finished'] {
    color: var(--green);
  }
  #position[data-state='waiting'] {
    color: var(--muted);
  }
  .segments {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    margin-top: 8px;
    font-weight: 560;
    overflow-wrap: normal;
  }
  .segments > div {
    position: relative;
    display: grid;
    grid-auto-flow: column;
    grid-auto-columns: 1fr;
    width: 12.25rem;
    padding-inline: 2px;
    font-size: var(--text-sm);
  }
  /* The visible track is 36 px tall within the 44 px tap targets. */
  .segments > div::before {
    content: '';
    position: absolute;
    inset: 4px 0;
    border-radius: 999px;
    background: var(--wash);
  }
  .segments label {
    position: relative;
    display: grid;
    align-items: center;
    text-align: center;
  }
  .segments label span {
    display: grid;
    align-items: center;
    min-height: 32px;
    border-radius: 999px;
  }
  .segments input {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    margin: 0;
    opacity: 0;
    cursor: pointer;
  }
  .segments input:focus-visible + span {
    outline: 3px solid var(--blue);
    outline-offset: 2px;
  }
  #ride-location:has(:global(#location)) {
    border-top: 1px solid var(--line);
    margin-top: 8px;
  }
  #distances {
    border-block: 1px solid var(--line);
    margin-top: 12px;
  }
  .limit-choice {
    display: grid;
    grid-template-columns: 1fr auto;
    align-items: center;
    column-gap: 0.5rem;
    padding-top: 3px;
    padding-bottom: 13px;
    font-weight: 560;
  }
  .limit-choice + .limit-choice {
    border-top: 1px solid var(--line);
  }
  .limit-choice select {
    grid-area: 1 / 2;
    appearance: none;
    height: 44px;
    min-width: 88px;
    padding: 0 20px 0 4px;
    border: 0;
    cursor: pointer;
    touch-action: manipulation;
    font: inherit;
    text-align: right;
    text-align-last: right;
    background-color: transparent;
    color: var(--blue);
  }
  .limit-choice::after {
    content: '';
    grid-area: 1 / 2;
    justify-self: end;
    pointer-events: none;
    width: 8px;
    height: 8px;
    margin: 0 4px 4px 0;
    transform: rotate(45deg);
    border: solid var(--blue);
    border-width: 0 2px 2px 0;
  }
  .limit-choice p {
    grid-column: 1 / -1;
    font-weight: 400;
  }
  #reset-distances {
    color: var(--blue);
  }
  #reset-ride,
  #ride-reset [role='alert'] {
    color: var(--destructive);
  }
  #reset-ride {
    margin-top: 12px;
  }
  #ride-reset .sheet {
    padding-top: 16px;
  }
  #ride-reset .capsule {
    display: block;
    margin: 20px auto 0;
    padding-inline: 24px;
    min-height: 48px;
    background: var(--destructive);
    color: var(--paper);
  }
  #alarm-settings {
    border-bottom: 1px solid var(--line);
    padding-top: 6px;
  }
  #alarm-help {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.375rem;
    width: 100%;
    font-weight: 620;
  }
  #alarm-help span {
    color: var(--blue);
  }
</style>
