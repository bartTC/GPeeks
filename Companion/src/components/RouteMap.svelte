<!--
@component
The full-screen map of the ride and the dashboard’s waypoint list.
The map itself is made by `lib/map.ts` and lives on the dashboard
card while this dialog is closed.
-->
<script lang="ts">
  import TimelineIcon from './TimelineIcon.svelte';
  import WaypointList from './WaypointList.svelte';
  import { untrack } from 'svelte';
  import { ride } from '../state/ride.svelte.ts';
  import { mapLocation, positionEvents } from '../state/location.svelte.ts';
  import { showDetails } from '../state/map.svelte.ts';
  import { setRideMap } from '../lib/map.ts';
  import { settings } from '../state/settings.svelte.ts';

  const data = $derived(ride.currentRide);
  const points = $derived(ride.visibleWaypoints);

  let view: HTMLDialogElement;
  let listing = $state(false);

  $effect(() => {
    const session = ride.currentSession;
    const visible = points;
    if (session)
      return untrack(() =>
        setRideMap(
          session.ride,
          visible,
          (point) => showDetails(session, point),
          mapLocation,
          positionEvents
        )
      );
  });

  /** Keep the timeline open under the map, including its current scroll position. */
  export function open() {
    view.showModal();
    view.focus({ preventScroll: true });
    return view;
  }

  /** Opens the waypoint list; its rows are made only once it is opened. */
  export function openWaypoints() {
    listing = true;
  }
</script>

<dialog
  id="map-view"
  bind:this={view}
  aria-label="Route map"
  aria-describedby="map-stats"
>
  <p id="map-stats" hidden>
    {#if data}{data.name} ·
      {settings.units.distanceText(data.totalDistance)}{data.hasElevation
        ? ' · ↑ ' + settings.units.short(data.ascent)
        : ''}{/if}
  </p>
  <div class="capsule floating-actions return">
    <button
      type="button"
      aria-label="Back to timeline"
      title="Back to timeline"
      onclick={() => view.close()}
    >
      <TimelineIcon size={24} />
    </button>
  </div>
  <div class="capsule floating-actions controls">
    <button id="fit-route" class="round" type="button" aria-label="Fit route">
      <svg
        width="21"
        height="21"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2.1"
        stroke-linecap="round"
        stroke-linejoin="round"
        aria-hidden="true"
      >
        <path d="M3 9V3h6m6 0h6v6m0 6v6h-6m-6 0H3v-6" />
      </svg>
    </button>
    <button
      id="map-locate"
      class="round"
      type="button"
      aria-label="Show my location"
      hidden
    >
      <svg
        width="21"
        height="21"
        viewBox="0 0 24 24"
        fill="currentColor"
        aria-hidden="true"
      >
        <path d="M2 11 22 2 13 22l-2-9z" />
      </svg>
    </button>
  </div>
  <label id="map-type" class="capsule floating-actions" title="Map type" hidden>
    <svg
      width="24"
      height="24"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.8"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="m12 3 10 5-10 5L2 8zM2 12l10 5 10-5M2 16l10 5 10-5" />
    </svg>
    <select aria-label="Map type">
      <option value="standard">Standard</option>
      <option value="satellite">Satellite</option>
      <option value="hybrid">Hybrid</option>
    </select>
  </label>
  <div id="map-stage">
    <div id="route-preview"></div>
    <div id="preview-tools">
      <button type="button" aria-label="Zoom in" id="zoom-in">+</button>
      <button type="button" aria-label="Zoom out" id="zoom-out">−</button>
    </div>
    <div id="apple-map" hidden></div>
  </div>
</dialog>

{#if listing && ride.currentSession}
  <WaypointList
    session={ride.currentSession}
    onclose={() => (listing = false)}
  />
{/if}

<style>
  #map-view {
    position: absolute;
    inset: 0 0 auto;
    margin: 0;
    width: 100%;
    max-width: none;
    height: calc(100dvh + 2 * var(--browser-space));
    max-height: none;
    box-shadow: none;
    border-radius: 0;
    overflow: hidden;
  }
  .floating-actions {
    position: absolute;
    z-index: 1;
    top: calc(var(--browser-space) + env(safe-area-inset-top) + 8px);
  }
  .return,
  #map-type {
    right: calc(env(safe-area-inset-right) + 14px);
  }
  #map-type {
    top: auto;
    bottom: calc(var(--browser-space) + env(safe-area-inset-bottom) + 14px);
    width: var(--action-size);
    height: var(--action-size);
    justify-content: center;
  }
  #map-type select {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    opacity: 0;
    cursor: pointer;
    font: inherit;
  }
  #map-type:has(select:focus-visible) {
    outline: 3px solid var(--blue);
    outline-offset: -3px;
  }
  .controls {
    left: calc(env(safe-area-inset-left) + 14px);
  }
  .floating-actions button:focus-visible {
    outline-offset: -3px;
  }
  #map-stage {
    position: relative;
    isolation: isolate;
    height: 100%;
    overflow: hidden;
  }
  #preview-tools {
    position: absolute;
    right: calc(env(safe-area-inset-right) + 14px);
    bottom: calc(var(--browser-space) + env(safe-area-inset-bottom) + 14px);
    pointer-events: none;
  }
  #apple-map,
  #route-preview {
    position: absolute;
    inset: 0;
  }
  #route-preview {
    overflow: auto;
    overscroll-behavior: contain;
    background: light-dark(#eff4f1, #162326);
  }
  #preview-tools button {
    pointer-events: auto;
    display: block;
    width: 44px;
    font-size: var(--text-xl);
    background: var(--paper);
    border-radius: 15px;
    box-shadow: 0 2px 9px #0001;
  }
  #zoom-out {
    margin-top: 8px;
  }
  /* The map renderer moves the stage between hosts and creates its own pins. */
  :global {
    .route-drawing {
      position: relative;
      background-image:
        linear-gradient(to right, var(--line) 1px, transparent 1px),
        linear-gradient(to bottom, var(--line) 1px, transparent 1px);
      background-size: 48px 48px;
      background-position: center;
    }
    .route-drawing > svg {
      width: 100%;
      height: 100%;
    }
    .route-drawing polyline {
      fill: none;
      stroke: var(--blue);
      stroke-linejoin: round;
      stroke-linecap: round;
      stroke-width: 4;
      vector-effect: non-scaling-stroke;
    }
    .map-pin,
    .route-end {
      position: absolute;
      transform: translate(-50%, -50%);
    }
    .route-end {
      width: 15px;
      height: 15px;
      border: 3px solid var(--paper);
      background: var(--blue);
      border-radius: 50%;
    }
    .map-pin {
      width: max-content;
      height: 44px;
      display: grid;
      place-items: center;
      transform: translate(-50%, calc(-50% - 38px));
    }
    .map-symbol {
      position: relative;
      display: flex;
      align-items: center;
      gap: 5px;
      width: max-content;
      height: 32px;
      padding: 2px;
      border: 2px solid var(--pin);
      border-radius: 999px;
      background: white;
      color: #141414;
      font-size: var(--text-xs);
      font-weight: 650;
      font-variant-numeric: tabular-nums;
      white-space: nowrap;
      box-shadow: 0 1px 5px #0003;
    }
    .map-symbol::before,
    .map-symbol::after {
      content: '';
      position: absolute;
      left: 50%;
      transform: translateX(-50%);
      pointer-events: none;
    }
    .map-symbol::before {
      top: calc(100% + 2px);
      width: 2px;
      height: 22px;
      background: #222;
      box-shadow: 0 0 0 1px white;
    }
    .map-symbol::after {
      top: calc(100% + 21px);
      width: 6px;
      height: 6px;
      border-radius: 50%;
      border: 1px solid #222;
      background: white;
      box-sizing: border-box;
    }
    .pin-dot,
    .map-stage-number {
      display: grid;
      place-items: center;
      min-width: 24px;
      height: 24px;
      border-radius: 999px;
      background: var(--pin);
      color: white;
    }
    .pin-dot svg {
      width: 17px;
      height: 17px;
    }
    .map-stage-number {
      background: #262626;
      padding: 0 4px;
      font-weight: 700;
    }
    .map-start,
    .map-cutoff:last-child {
      padding-right: 8px;
    }
    .map-start,
    .map-start .pin-dot {
      border-radius: 7px;
    }
    .map-cutoff::before {
      content: '⚑';
      color: #555;
      margin-right: 3px;
    }
    #map-slot #map-stage {
      position: absolute;
      inset: 0;
    }
    #map-slot #preview-tools {
      display: none;
    }
    #map-slot #route-preview {
      overflow: clip;
      background: linear-gradient(140deg, #195878, #197565 64%, #155260);
    }
    #map-slot .route-drawing {
      position: absolute;
      inset: 0;
      background: none;
      isolation: isolate;
    }
    #map-slot .route-drawing::before {
      content: '';
      position: absolute;
      inset: 0;
      z-index: -1;
      background: url('/contours.svg') 53% 34% / cover;
      opacity: 0.42;
    }
    #map-slot .route-drawing polyline {
      stroke: var(--dashboard-track);
      stroke-width: 3;
      filter: drop-shadow(0 1px 1px #082321);
    }
    #map-slot #apple-map {
      pointer-events: none;
    }
    #map-slot #apple-map a {
      pointer-events: auto;
    }

    .map-symbol {
      box-sizing: border-box;
    }
    .map-symbol svg {
      filter: drop-shadow(0 1px 1px #0002);
    }
    .map-rider {
      display: block;
      box-sizing: border-box;
      pointer-events: none;
      width: 20px;
      height: 20px;
      border-radius: 50%;
      border: 3px solid white;
      background: #007aff;
      box-shadow:
        0 0 0 7px #007aff38,
        0 1px 5px #0006;
    }
    .route-drawing > .map-rider {
      position: absolute;
      transform: translate(-50%, -50%);
    }
    .route-drawing {
      overflow: clip;
    }
  }
</style>
