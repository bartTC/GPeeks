<script lang="ts">
  import { onMount } from 'svelte';
  import { preferences } from '#ride-runtime';
  import { ride } from './ride.svelte.ts';
  import { key, choices, gpsUI, settings, readLimits, storeLimits } from './settings.svelte.ts';
  import { defaultLimits } from './position.js';
  import { applyLimits } from './location.js';
  import { setMapTheme } from './map.js';
  import AlarmSetup from './AlarmSetup.svelte';
  import LocationButton from './LocationButton.svelte';

  const demo = __DEMO__;
  let guide = $state<AlarmSetup>();
  let setupButton = $state<HTMLButtonElement>();
  let panel: HTMLDialogElement;
  let limitsOnly = $state(false);
  export function open(distances = false) {
    limitsOnly = distances;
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
  const system = matchMedia('(prefers-color-scheme: dark)');
  let choice = $state('system');
  try {
    const saved = preferences?.getItem(themeKey);
    if (saved === 'dark' || saved === 'light') choice = saved;
  } catch {
    /* Use the system default. */
  }

  function applyTheme() {
    const theme = choice === 'system' ? (system.matches ? 'dark' : 'light') : choice;
    document.documentElement.dataset.theme = theme;
    document.querySelector<HTMLMetaElement>('meta[name="theme-color"]')!.content =
      theme === 'dark' ? '#12342f' : '#e2f5ee';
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

  const fields = [
    { id: 'track', name: 'trackLimitMeters', label: 'Track distance limit' },
    { id: 'arrival', name: 'arrivalRadiusMeters', label: 'Arrival radius' },
    { id: 'break', name: 'breakRadiusMeters', label: 'Break radius' },
    { id: 'departure', name: 'departureBufferMeters', label: 'Departure buffer' },
    { id: 'accuracy', name: 'maxAccuracy', label: 'GPS accuracy' }
  ] as const;
  const limits = $derived(settings.limits);
  const help = $derived.by(() => {
    const { trackLimitMeters, arrivalRadiusMeters, breakRadiusMeters, departureBufferMeters, maxAccuracy } =
      limits;
    const waypoint = arrivalRadiusMeters + departureBufferMeters;
    const stop = breakRadiusMeters + departureBufferMeters;
    return {
      track: `More than ${trackLimitMeters} m from the route? You’ll see “Off track” and only the straight-line distance to your next waypoint.`,
      arrival: `The timeline marks a waypoint as reached when you’re within ${arrivalRadiusMeters} m of it.`,
      break: `Your planned break appears when you’re within ${breakRadiusMeters} m of the stop.`,
      departure:
        `Ride an extra ${departureBufferMeters} m beyond the radius to start the next leg. ` +
        (waypoint === stop
          ? `That’s ${waypoint} m past the waypoint or stop.`
          : `That’s ${waypoint} m past a waypoint or ${stop} m past a planned stop.`),
      accuracy: `If GPS could be off by more than ${maxAccuracy} m, you’ll see your last reliable position.`
    };
  });

  function save(next: typeof defaultLimits) {
    storeLimits(next);
    applyLimits(next);
  }
  function changeLimit(name: keyof typeof defaultLimits, value: number) {
    save({ ...limits, [name]: value });
    if (name === 'trackLimitMeters' && panel.classList.contains('limits-only')) panel.close();
  }
  function syncLimits(event: StorageEvent) {
    if (!preferences || (event.key !== key && event.key !== null)) return;
    settings.limits = readLimits();
    applyLimits(settings.limits);
  }
  onMount(() => {
    applyTheme();
    system.addEventListener('change', applyTheme);
    return () => system.removeEventListener('change', applyTheme);
  });
</script>

<svelte:window onstorage={syncLimits} />

<dialog
  id="preferences"
  class={['map-sheet', { 'limits-only': limitsOnly }]}
  aria-labelledby="settings-title"
  bind:this={panel}
>
  <header>
    <h2 id="settings-title">{limitsOnly ? 'Distance settings' : 'Settings'}</h2>
    <button class="round" aria-label="Close settings" onclick={() => panel.close()}>✕</button>
  </header>
  <div class="sheet">
    <section id="alarm-settings">
      {#if !demo}
        <button id="alarm-help" bind:this={setupButton} type="button" onclick={() => guide?.open()}>
          Alarm shortcut <span>{settings.shortcutReady ? 'Marked ready ›' : 'Set up ›'}</span>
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
    <fieldset id="appearance">
      <legend>Appearance</legend>
      {#each ['System', 'Light', 'Dark'] as mode}
        <label
          >{mode}<input
            type="radio"
            name="theme"
            value={mode.toLowerCase()}
            checked={choice === mode.toLowerCase()}
            onchange={changeTheme}
          /></label
        >
      {/each}
    </fieldset>
    <div id="ride-location" hidden={demo}>
      {#if ride.currentSession}<LocationButton />{/if}
      <div id="position" role="status" hidden={!gpsUI.position} data-state={gpsUI.position?.status}>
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
            onchange={(event) => changeLimit(name, Number(event.currentTarget.value))}
          >
            {#each choices[name] as value}
              <option {value}>{name === 'departureBufferMeters' ? '+' : ''}{value} m</option>
            {/each}
          </select>
          <p id={id + '-help'}>{help[id]}</p>
        </div>
      {/each}
      <button type="button" id="reset-distances" onclick={() => save({ ...defaultLimits })}
        >Reset distances</button
      >
    </section>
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
