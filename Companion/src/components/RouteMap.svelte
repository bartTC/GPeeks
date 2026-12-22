<!--
@component
The full-screen map of the ride, the waypoint list and the details sheet of
a waypoint. The map itself is made by `lib/map.ts` and lives on the dashboard
card while this dialog is closed.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { ride } from '../state/ride.svelte.ts';
  import { mapLocation, positionEvents } from '../state/location.svelte.ts';
  import { selected, showDetails } from '../state/map.svelte.ts';
  import { setRideMap, listColors } from '../lib/map.ts';
  import { distanceText, integer } from '../lib/numbers.ts';

  const data = $derived(ride.currentRide);
  const points = $derived(ride.visibleWaypoints);
  const colors: Record<string, string> = listColors;
  let detail: HTMLDialogElement;
  let list: HTMLDialogElement;

  $effect(() => {
    if (selected.open) {
      detail.showModal();
      detail.scrollTop = 0;
    }
  });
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

  /** Opens the waypoint list; its rows are made only once it is opened. */
  export function openWaypoints() {
    listing = true;
    list.showModal();
    list.scrollTop = 0;
  }
</script>

<dialog id="map-view" aria-label="Route map">
  <header>
    <button
      class="round"
      type="button"
      aria-label="Back to ride"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
    >
      <svg
        width="22"
        height="22"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2.5"
        stroke-linecap="round"
        stroke-linejoin="round"
        aria-hidden="true"
      >
        <path d="m15 4-8 8 8 8" />
      </svg>
    </button>
    <div>
      <h2 id="map-title">{data?.name}</h2>
      <p id="map-stats">
        {#if data}{distanceText(data.totalDistance)}{data.hasElevation
            ? ' · ↑ ' + integer(data.ascent) + ' m'
            : ''}{/if}
      </p>
    </div>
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
  </header>
  <div id="map-stage">
    <div id="route-preview"></div>
    <div id="preview-tools">
      <button type="button" aria-label="Zoom in" id="zoom-in">+</button>
      <button type="button" aria-label="Zoom out" id="zoom-out">−</button>
    </div>
    <div id="apple-map" hidden></div>
  </div>
  <button
    id="waypoints"
    disabled={!points.length}
    onclick={openWaypoints}
    type="button"
    aria-label="Waypoints"
  >
    <svg
      viewBox="0 0 24 24"
      width="21"
      height="21"
      fill="none"
      stroke="currentColor"
      stroke-width="2.1"
      stroke-linecap="round"
      aria-hidden="true"
    >
      <path d="M3 6h.1M3 12h.1M3 18h.1M8 6h13M8 12h13M8 18h13" />
    </svg>
    Waypoints <span>{integer(points.length)}</span>
  </button>
</dialog>

<dialog
  id="map-points"
  bind:this={list}
  onclose={() => (listing = false)}
  class="map-sheet"
  aria-labelledby="list-title"
>
  <header>
    <h2 id="list-title">Waypoints</h2>
    <button
      class="round"
      aria-label="Close list"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
      >✕</button
    >
  </header>
  <div id="map-list">
    {#if listing}
      {#each points as point, index}
        <div class="waypoint-row">
          <button
            type="button"
            aria-label={point.name}
            onclick={() =>
              ride.currentSession && showDetails(ride.currentSession, point)
            }
          >
            <span class="pin-dot" style:--pin={colors[point.kind]}>{
              integer(index + 1)
            }</span>
          </button>
          <span>{point.name}</span>
          <small>{
            point.distance === null ? 'Off track' : distanceText(point.distance)
          }</small>
        </div>
      {/each}
    {/if}
  </div>
</dialog>

<dialog
  id="map-detail"
  bind:this={detail}
  onclose={() => (selected.open = false)}
  class="map-sheet"
  aria-labelledby="point-title"
>
  <header>
    <div>
      <div id="point-kind">{selected.kind}</div>
      <h2 id="point-title" class={{ 'long-name': selected.name.length > 50 }}>{
        selected.name
      }</h2>
    </div>
    <button
      class="round"
      aria-label="Close details"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="point-note" hidden={!selected.note}>
      {selected.note}
    </p>
    <dl id="point-data">
      {#each selected.fields as row}
        <div>
          <dt>{row.key}</dt>
          <dd class={row.state}>{row.value}</dd>
        </div>
      {/each}
    </dl>
    <a
      id="open-apple"
      href={selected.href}
      aria-label="Open in Apple Maps"
      target="_blank"
      rel="noopener noreferrer"
      >Open in Apple Maps ↗</a
    >
  </div>
</dialog>

<style>
  #map-view {
    width: 100%;
    max-width: none;
    height: 100dvh;
    max-height: none;
    border-radius: 0;
    padding: env(safe-area-inset-top) 0 env(safe-area-inset-bottom);
  }
  #map-view[open] {
    display: flex;
    flex-direction: column;
  }
  #map-title {
    overflow: hidden;
    font-size: 18px;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  #map-stats {
    color: var(--muted);
    font-size: 14px;
    font-variant-numeric: tabular-nums;
  }
  #map-stage {
    position: relative;
    isolation: isolate;
    flex: 1;
    min-height: 0;
    overflow: hidden;
  }
  #preview-tools {
    position: absolute;
    right: 0.75rem;
    bottom: 0.75rem;
    pointer-events: none;
  }
  #map-view header {
    padding: 9px 14px;
    gap: 10px;
    text-align: center;
  }
  #map-view header div,
  #map-detail header div {
    min-width: 0;
  }
  #map-view .round {
    color: var(--blue);
  }
  #waypoints,
  #open-apple {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.5rem;
    width: fit-content;
    margin-inline: auto;
    color: var(--blue);
    font-weight: 600;
  }
  #waypoints {
    min-height: 54px;
  }
  #open-apple {
    min-height: 46px;
    text-decoration-line: none;
  }
  #waypoints span {
    color: var(--muted);
    font-weight: 500;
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
    font-size: 24px;
    background: var(--paper);
    border-radius: 15px;
    box-shadow: 0 2px 9px #0001;
  }
  #zoom-out {
    margin-top: 8px;
  }
  .waypoint-row button {
    display: grid;
    place-items: center;
    flex: none;
    border-radius: 50%;
  }
  .waypoint-row {
    display: flex;
    align-items: center;
    gap: 0.375rem;
    padding: 0.375rem 1.25rem 0.375rem 0.875rem;
    font-weight: 550;
  }
  .waypoint-row + .waypoint-row {
    border-top: 1px solid var(--line);
  }
  #map-list small {
    flex: none;
    margin-left: auto;
    color: var(--muted);
  }
  #point-kind {
    margin-bottom: 3px;
    color: var(--muted);
    font-size: 14px;
    font-weight: 550;
  }
  #point-note {
    margin-block: 1rem;
    color: var(--ink);
    font-size: 19px;
    line-height: 1.45;
    white-space: pre-wrap;
  }
  #point-data {
    margin-top: 0.375rem;
    margin-bottom: 0.625rem;
  }
  #point-data div {
    display: flex;
    justify-content: space-between;
    gap: 0.625rem;
    padding-block: 9px;
    border-bottom: 1px solid var(--line);
  }
  #point-data dt {
    flex-shrink: 0;
    color: var(--muted);
  }
  #point-data dd {
    margin: 0;
    font-variant-numeric: tabular-nums;
    font-weight: 550;
    text-align: right;
  }
  #point-title {
    font-size: 24px;
    line-height: 1.15;
  }
  #map-detail header:has(.long-name) {
    position: static;
  }
  #point-data .late {
    background: light-dark(#ffae54, #ffaf68);
    color: #381b00;
    border-radius: 14px;
    padding: 0 8px;
  }
  #point-data .tight {
    color: var(--orange);
  }
  #point-data .ok {
    color: var(--green);
  } /* The map renderer moves the stage between hosts and creates its own pins. */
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
      border: 3px solid var(--blue);
      background: var(--paper);
      border-radius: 50%;
    }
    .route-end:last-of-type {
      background: var(--blue);
      border-color: var(--paper);
    }
    .map-pin {
      width: 44px;
      height: 44px;
      display: grid;
      place-items: center;
    }
    .pin-dot {
      display: grid;
      place-items: center;
      flex: none;
      border-radius: 50%;
      background: var(--pin);
      color: white;
      font-size: 14px;
      font-weight: 700;
      letter-spacing: -0.025em;
      width: 32px;
      height: 32px;
      border: 2px solid white;
      box-shadow: 0 1px 5px #0003;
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
