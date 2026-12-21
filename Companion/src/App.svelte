<script lang="ts">
  import { onMount } from 'svelte';
  import Dashboard from './Dashboard.svelte';
  import Settings from './Settings.svelte';
  import Timeline from './Timeline.svelte';
  import RouteMap from './RouteMap.svelte';
  import LocationAccess from './LocationAccess.svelte';
  import { startup, openFile } from './app.js';
  import { watchLocation } from './location.js';
  import { setupUpdates } from './updates.js';

  let map: RouteMap;
  let timeline: Timeline;
  let settings: Settings;
  let dashboard: Dashboard;
  let errorDialog: HTMLDialogElement;
  let portrait: HTMLDialogElement;
  let errorMessage = $state('');
  let ready: Promise<void>;
  const landscape = matchMedia('(orientation: landscape) and (pointer: coarse)');

  function checkOrientation() {
    if (landscape.matches) portrait.showModal();
    else portrait.close();
  }

  onMount(() => {
    landscape.addEventListener('change', checkOrientation);
    checkOrientation();
    const stop = watchLocation();
    ready = startup();
    if (!__DEMO__) setupUpdates();
    return () => {
      landscape.removeEventListener('change', checkOrientation);
      stop();
    };
  });

  async function load(file: File) {
    // Finish restoring the previous ride before accepting a new one.
    await ready;
    await openFile(file, (message: string) => {
      errorMessage = message;
      portrait.close();
      errorDialog.showModal();
      checkOrientation();
    });
  }
</script>

<Dashboard
  bind:this={dashboard}
  openWaypoints={() => map.openWaypoints()}
  openTimeline={() => timeline.open()}
  openSettings={() => settings.open()}
  {load}
/>
<Settings bind:this={settings} />
<Timeline bind:this={timeline} openLimits={() => settings.open(true)} />
<RouteMap bind:this={map} />
<LocationAccess />

<dialog id="error" bind:this={errorDialog} aria-labelledby="error-title">
  <header>
    <h2 id="error-title">Cannot open GPX</h2>
    <button class="round" aria-label="Close" onclick={(event) => event.currentTarget.closest('dialog')?.close()}
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="message">{errorMessage}</p>
    <button
      class="primary flex items-center justify-center"
      id="retry"
      onclick={() => {
        errorDialog.close();
        dashboard.chooseFile();
      }}>Choose another file</button
    >
  </div>
</dialog>

<dialog id="portrait" bind:this={portrait} oncancel={(e) => e.preventDefault()} aria-labelledby="turn-phone">
  <svg
    width="54"
    height="54"
    viewBox="0 0 48 48"
    fill="none"
    stroke="currentColor"
    stroke-width="2.4"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
  >
    <rect x="17" y="6" width="21" height="36" rx="5" />
    <path d="M25 37.5h5M11 33a16 16 0 0 1 0-22m-8 1 8-1 .5 8" />
  </svg>
  <span id="turn-phone">Turn your phone upright</span>
</dialog>
