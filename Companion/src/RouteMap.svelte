<script lang="ts">
  import { untrack } from 'svelte';
  import { ride } from './ride.svelte.ts';
  import { selected } from './map.svelte.ts';
  import { setRideMap, showDetails, listColors } from './map.js';
  import { distanceText, integer } from './numbers.js';

  const data = $derived(ride.currentRide);
  const points = $derived(ride.visibleWaypoints);
  const colors: Record<string, string> = listColors;
  let list: HTMLDialogElement;
  let listing = $state(false);

  $effect(() => {
    const session = ride.currentSession;
    const visible = points;
    if (session) return untrack(() => setRideMap(session, visible));
  });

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
        aria-hidden="true"><path d="m15 4-8 8 8 8" /></svg
      >
    </button>
    <div>
      <h2 id="map-title">{data?.name}</h2>
      <p id="map-stats">
        {#if data}{distanceText(data.totalDistance)}{data.hasElevation
            ? ' · ↑ ' + integer(data.ascent) + ' m'
            : ''}{/if}
      </p>
    </div>
    <button id="map-locate" class="round" type="button" aria-label="Show my location" hidden>
      <svg width="21" height="21" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"
        ><path d="M2 11 22 2 13 22l-2-9z" /></svg
      >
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
        aria-hidden="true"><path d="M3 9V3h6m6 0h6v6m0 6v6h-6m-6 0H3v-6" /></svg
      >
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
  <button id="waypoints" disabled={!points.length} onclick={openWaypoints} type="button" aria-label="Waypoints">
    <svg
      viewBox="0 0 24 24"
      width="21"
      height="21"
      fill="none"
      stroke="currentColor"
      stroke-width="2.1"
      stroke-linecap="round"
      aria-hidden="true"><path d="M3 6h.1M3 12h.1M3 18h.1M8 6h13M8 12h13M8 18h13" /></svg
    >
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
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}>✕</button
    >
  </header>
  <div id="map-list">
    {#if listing}
      {#each points as point, index}
        <div class="waypoint-row">
          <button
            type="button"
            aria-label={point.name}
            onclick={() => showDetails(ride.currentSession, point, undefined)}
          >
            <span class="pin-dot" style:--pin={colors[point.kind]}>{integer(index + 1)}</span>
          </button>
          <span>{point.name}</span>
          <small>{point.distance === null ? 'Off track' : distanceText(point.distance)}</small>
        </div>
      {/each}
    {/if}
  </div>
</dialog>

<dialog id="map-detail" class="map-sheet" aria-labelledby="point-title">
  <header>
    <div>
      <div id="point-kind">{selected.kind}</div>
      <h2 id="point-title" class={{ 'long-name': selected.name.length > 50 }}>{selected.name}</h2>
    </div>
    <button
      class="round"
      aria-label="Close details"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}>✕</button
    >
  </header>
  <div class="sheet">
    <p id="point-note" hidden={!selected.note}>{selected.note}</p>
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
      rel="noopener noreferrer">Open in Apple Maps ↗</a
    >
  </div>
</dialog>
