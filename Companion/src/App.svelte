<!--
@component
The whole app: the dashboard, with the map, Settings, the timeline and the
location dialog over it. On mount it restores the saved ride, starts
following location and checks for updates. A phone held in landscape is asked
to turn upright.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import Dashboard from './components/Dashboard.svelte';
  import Settings from './components/Settings.svelte';
  import RideReset from './components/RideReset.svelte';
  import Timeline from './components/Timeline.svelte';
  import AlarmPicker from './components/AlarmPicker.svelte';
  import WaypointDetails from './components/WaypointDetails.svelte';
  import { selected } from './state/map.svelte.ts';
  import RouteMap from './components/RouteMap.svelte';
  import LocationAccess from './components/LocationAccess.svelte';
  import { startup, openFile } from './state/ride.svelte.ts';
  import { watchLocation } from './state/location.svelte.ts';
  import { setupUpdates } from './state/release.svelte.ts';

  let map: RouteMap;
  let timeline: Timeline;
  let alarm: AlarmPicker;
  const openAlarm: AlarmPicker['open'] = (...args) => alarm.open(...args);
  let reset: RideReset;
  const openReset: RideReset['open'] = (onreset) => reset.open(onreset);
  let settings: Settings;
  let dashboard: Dashboard;
  let errorDialog: HTMLDialogElement;
  let portrait: HTMLDialogElement;
  let errorMessage = $state('');
  let ready: Promise<void>;
  const landscape = matchMedia(
    '(orientation: landscape) and (pointer: coarse)'
  );

  function checkOrientation() {
    if (landscape.matches) portrait.showModal();
    else portrait.close();
  }

  // Safari doesn't report the individual bar heights. Extend both ends by
  // their combined height and centre the visible part between them.
  function framePage() {
    const root = document.documentElement;
    const space = matchMedia('(display-mode: browser) and (pointer: coarse)')
      .matches
      ? Math.max(0, screen.height - innerHeight)
      : 0;
    root.style.setProperty('--browser-space', space + 'px');
    if (
      !document.querySelector('#ride-timeline[open]') ||
      document.querySelector('#map-view[open]')
    )
      window.scrollTo(0, space);
  }

  onMount(() => {
    framePage();
    window.addEventListener('resize', framePage);
    const screens = new MutationObserver(framePage);
    for (const screen of document.querySelectorAll(
      '#ride-timeline, #map-view, main.phone'
    ))
      screens.observe(screen, { attributeFilter: ['open', 'hidden'] });
    landscape.addEventListener('change', checkOrientation);
    checkOrientation();
    const stop = watchLocation();
    ready = startup();
    if (!__DEMO__) setupUpdates();
    return () => {
      screens.disconnect();
      window.removeEventListener('resize', framePage);
      landscape.removeEventListener('change', checkOrientation);
      stop();
    };
  });

  /** Opens a chosen file; a file that cannot be used shows the error dialog. */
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
<Settings bind:this={settings} {openReset} />
<Timeline
  bind:this={timeline}
  {openAlarm}
  {openReset}
  openMap={() => map.open()}
/>
<RideReset bind:this={reset} />
<RouteMap bind:this={map} />
{#if selected.current}
  <WaypointDetails {...selected.current} {openAlarm} />
{/if}
<AlarmPicker
  bind:this={alarm}
  onrequest={(stamp) => timeline.showRequest(stamp)}
/>
<LocationAccess />

<dialog id="error" bind:this={errorDialog} aria-labelledby="error-title">
  <header>
    <h2 id="error-title">Cannot open GPX</h2>
    <button
      class="round"
      aria-label="Close"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="message">{errorMessage}</p>
    <button
      class="primary"
      id="retry"
      onclick={() => {
        errorDialog.close();
        dashboard.chooseFile();
      }}
      >Choose another file</button
    >
  </div>
</dialog>

<dialog
  id="portrait"
  bind:this={portrait}
  oncancel={(e) => e.preventDefault()}
  aria-labelledby="turn-phone"
>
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

<style>
  #retry {
    display: flex;
    align-items: center;
    justify-content: center;
  }
  #portrait {
    outline: none;
    border: 0;
    box-shadow: none;
    background: transparent;
    color: light-dark(#121419, #fafafa);
    font:
      600 var(--text-base)/1.3 -apple-system,
      system-ui,
      sans-serif;
    text-align: center;
  }
  #portrait::backdrop {
    background: light-dark(#fff, #161719);
  }
  #portrait svg {
    display: block;
    margin: 0 auto 14px;
    color: light-dark(#0067db, #61afff);
  }
</style>
