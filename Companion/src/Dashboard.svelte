<script lang="ts">
  import { integer, km } from './numbers.js';
  import { settings } from './settings.svelte.ts';
  import { ride } from './ride.svelte.ts';
  import { canReload } from './app.js';
  import { release } from './release.svelte.ts';
  import { shouldReload, reloadLatest } from './updates.js';
  import LocationButton from './LocationButton.svelte';
  import ElevationProfile from './ElevationProfile.svelte';

  let {
    openWaypoints,
    openSettings,
    openTimeline,
    load
  }: {
    openWaypoints: () => void;
    openTimeline: () => void;
    openSettings: () => void;
    load: (file: File) => Promise<void>;
  } = $props();
  const demo = __DEMO__;
  const revision = __REVISION__;
  let opening = $state(false);
  let updating = $state(false);
  let picker: HTMLInputElement;
  const data = $derived(ride.currentRide);
  const start = $derived(data?.settings?.start);
  // Use the date and clock in the plan's own offset, even when travelling.
  const date = $derived(
    start
      ? new Date(start.slice(0, 10)).toLocaleDateString('en-GB', {
          weekday: 'short',
          day: 'numeric',
          month: 'long',
          year: 'numeric',
          timeZone: 'UTC'
        }) +
          ' · ' +
          start.slice(11, 16)
      : ''
  );

  export function chooseFile() {
    picker.click();
  }

  async function selectFile() {
    const file = picker.files?.[0];
    if (!file || opening || updating) return;
    picker.value = '';
    opening = true;
    try {
      await load(file);
    } finally {
      opening = false;
    }
  }

  async function reloadApp(event: MouseEvent) {
    if (demo || opening || updating || !shouldReload(event) || !canReload()) return;
    updating = true;
    try {
      await reloadLatest();
    } finally {
      updating = false;
    }
  }
</script>

<main hidden={settings.guide} class="phone relative isolate flex w-full flex-col overflow-hidden">
  <input
    id="file"
    bind:this={picker}
    onchange={selectFile}
    type="file"
    accept=".gpx,application/gpx+xml"
    hidden
  />
  <div class="home-scroll flex flex-1 flex-col overflow-auto">
    <div class="home">
      <header class="home-header flex items-center">
        <img width="42" height="42" src="./apple-touch-icon.png" alt="" />
        <div>GPeeks <span>Companion</span></div>
        <button
          type="button"
          class="round gear"
          id="settings"
          onclick={openSettings}
          aria-label="Settings"
          aria-haspopup="dialog"
        >
          <svg
            viewBox="0 0 24 24"
            width="25"
            height="25"
            stroke="currentColor"
            stroke-width="1.75"
            fill="none"
            stroke-linejoin="round"
            aria-hidden="true"
          >
            <path
              d="M9.6 2h4.8l.6 2.5 2 .9 2.3-1.2 3.3 5.2-2 1.8v1.6l2 1.8-3.3 5.2-2.3-1.2-2 .9-.6 2.5H9.6L9 19.5l-2-.9-2.3 1.2-3.3-5.2 2-1.8v-1.6l-2-1.8 3.3-5.2L7 5.4 9 4.5Z"
            />
            <circle cx="12" cy="12" r="3.6" />
          </svg>
        </button>
      </header>
      <div hidden={!!data || demo} class="welcome flex flex-1 flex-col items-center justify-center text-center">
        <div class="brand aspect-square overflow-hidden"><img src="./apple-touch-icon.png" alt="" /></div>
        <h1>GPeeks<span>Companion</span></h1>
        <button
          id="open"
          type="button"
          onclick={chooseFile}
          disabled={opening || updating}
          class="primary flex items-center justify-center"
        >
          <svg
            width="23"
            height="23"
            viewBox="0 0 24 24"
            stroke="currentColor"
            stroke-width="1.9"
            fill="none"
            stroke-linejoin="round"
            aria-hidden="true"
          >
            <path d="M2 7V5a1 1 0 0 1 1-1h5l3 3h10a1 1 0 0 1 1 1v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7Zm0 2h20" />
          </svg>
          <span>{opening ? 'Opening…' : 'Open GPX'}</span>
        </button>
        {#if !data}<LocationButton />{/if}
      </div>

      <section id="dashboard" aria-labelledby="ride-title" hidden={!data}>
        <article class="ride-card">
          <div id="map-slot">
            <h2 id="map-heading">Loaded GPX</h2>
          </div>
          <div class="ride-info">
            <h1 id="ride-title">{data?.name || data?.filename}</h1>
            <div id="ride-date" class="flex items-center" hidden={!start}>
              <svg
                width="17"
                height="17"
                viewBox="0 0 24 24"
                stroke="currentColor"
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="1.85"
                fill="none"
                aria-hidden="true"
              >
                <rect x="3" y="5" width="18" height="16" rx="3" /><path d="M7 3v4m10-4v4M3 10h18" />
              </svg>
              <time datetime={start}>{date}</time>
            </div>
            <div class="ride-stats flex justify-between">
              <div><b id="distance">{km(data?.totalDistance ?? 0)}<small>{' km'}</small></b>Distance</div>
              <div>
                <b id="ascent"
                  >{#if data?.hasElevation}{integer(data.ascent)}<small>{' m'}</small>{:else}—{/if}</b
                >Ascent
              </div>
              <button
                id="ride-points"
                onclick={openWaypoints}
                disabled={!ride.visibleWaypoints.length}
                type="button"
                aria-haspopup="dialog"
              >
                <b>{integer(ride.visibleWaypoints.length)}</b> Waypoints
                <svg
                  width="13"
                  height="13"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="3"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  aria-hidden="true"><path d="m9 6 6 6-6 6" /></svg
                >
              </button>
            </div>
            {#if data}<ElevationProfile ride={data} />{/if}
            <button
              id="timeline"
              onclick={openTimeline}
              type="button"
              class="primary flex items-center justify-center"
              aria-haspopup="dialog"
            >
              <svg
                width="19"
                height="23"
                viewBox="0 0 20 24"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                stroke-linecap="round"
                aria-hidden="true"
              >
                <circle cx="4" cy="4" r="2.3" /><circle cx="4" cy="20" r="2.3" /><path
                  d="M4 6.4v11.2M10 4h8m-8 16h8M10 12h5"
                />
              </svg>
              Open timeline
            </button>
          </div>
        </article>
        <button
          id="replace"
          type="button"
          class="flex items-center"
          onclick={chooseFile}
          disabled={opening || updating}
        >
          <svg
            width="20"
            height="20"
            viewBox="0 0 24 24"
            stroke="currentColor"
            stroke-width="2"
            stroke-linecap="round"
            stroke-linejoin="round"
            fill="none"
            aria-hidden="true"><path d="M3.5 7.5h17l-4.6-4.4m4.6 13.4h-17l4.6 4.4" /></svg
          >
          <span>{opening ? 'Opening…' : 'Replace GPX'}</span>
        </button>
      </section>
      <div id="storage" role="status" hidden={!ride.message} data-saved={ride.saved || undefined}>
        {ride.message}
      </div>
    </div>
  </div>
  <div id="release" class={['flex items-center justify-center', { demo }]}>
    {#if demo}
      Simulator · Open timeline to play
    {:else}
      <button
        type="button"
        id="reload"
        class="flex items-center"
        disabled={opening || updating}
        data-state={release.state}
        title={release.state === 'current' ? 'Double-tap to reload' : ''}
        onclick={reloadApp}
      >
        <svg
          width="16"
          height="16"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2.2"
          stroke-linecap="round"
          stroke-linejoin="round"
          aria-hidden="true"
        >
          <path d="M20 5v6h-6M20 11a8 8 0 1 0-1.6 6" />
        </svg>
        <span aria-live="polite">{release.text}</span>
      </button>
      <code id="revision" title="Running version">{revision}</code>
    {/if}
  </div>
</main>
