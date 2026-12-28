<!--
@component
List visible stops from finish to start, with off-track points outside the
route. The list stays open underneath the editable waypoint details.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import { createSubscriber } from 'svelte/reactivity';
  import type { RideSession } from '../lib/forecast.ts';
  import { ride as activeRide } from '../state/ride.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { routeRows } from '../lib/route-rows.ts';
  import { shortDuration, timelineClock } from '../lib/time.ts';
  import type { Target } from '../lib/types.ts';
  import { positionEvents } from '../state/location.svelte.ts';
  import { showDetails } from '../state/map.svelte.ts';
  import { bottomSheet } from './bottomSheet.ts';
  import StopRow from './StopRow.svelte';

  let { session, onclose }: { session: RideSession; onclose: () => void } =
    $props();
  let list: HTMLDialogElement;
  const ride = $derived(session.ride);

  // The session mutates stops in place while the details sheet covers the list.
  const watchBreaks = createSubscriber((update) => {
    positionEvents.addEventListener('breakchange', update);
    return () => positionEvents.removeEventListener('breakchange', update);
  });
  function plannedBreak(point: Target) {
    watchBreaks();
    return point.id === 'finish' ? null : point.stop;
  }
  const outside = $derived(
    ride.waypoints.filter((p) => !p.hidden && p.distance === null)
  );
  const start = $derived(activeRide.start);
  const rideClock = $derived(
    start && timelineClock(start, Date.parse(start) / 1000)
  );

  // Without a planned start, use the offset in the deadline itself.
  function deadline(cutoff?: string | null) {
    if (!cutoff) return '';
    const seconds = Date.parse(cutoff) / 1000;
    return (rideClock || timelineClock(cutoff, seconds))(seconds);
  }

  onMount(() => {
    list.showModal();
    list.focus({ preventScroll: true });
  });
</script>

<dialog
  id="map-points"
  class="map-sheet"
  aria-labelledby="list-title"
  bind:this={list}
  {@attach bottomSheet}
  {onclose}
>
  <header>
    <h2 id="list-title">Waypoints</h2>
    <button class="round" aria-label="Close list" data-dismiss>
      <svg
        viewBox="0 0 24 24"
        width="20"
        height="20"
        fill="none"
        stroke="currentColor"
        stroke-linecap="round"
        stroke-width="2"
        aria-hidden="true"
      >
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  <div id="map-list" class="sheet">
    {#key activeRide.edits}
      <ol class="stop-list">
        {#each routeRows(ride).reverse() as { point }, index (point.id)}
          {const stop = $derived(plannedBreak(point))}
          <li class={{ planned: !!stop }}>
            {#if stop}
              <div class="break-total">
                <svg
                  width="16"
                  height="16"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="2"
                  stroke-linecap="round"
                  aria-hidden="true"
                >
                  <circle cx="12" cy="12" r="9" />
                  <path d="M12 7v5l3.5 2" />
                </svg>
                Planned break <b>{shortDuration(stop)}</b>
              </div>
            {/if}
            <StopRow
              name={point.name}
              first={index === 0}
              value={settings.units.fromStart(point.distance)}
              cutoff={deadline(point.cutoff)}
              onselect={() => showDetails(session, point)}
            />
          </li>
        {/each}
      </ol>
      {#if outside.length}
        <h3>Off track</h3>
        <ul>
          {#each outside as point (point.id)}
            <li>
              <StopRow
                name={point.name}
                cutoff={deadline(point.cutoff)}
                onselect={() => showDetails(session, point)}
              />
            </li>
          {/each}
        </ul>
      {/if}
    {/key}
  </div>
</dialog>

<style>
  #map-points {
    overflow-y: auto;
    scroll-padding-top: 5rem;
  }
  #map-list {
    padding-top: 14px;
  }
  .planned {
    --tint: light-dark(#edf6ff, #132a41);
    --inset: 10px;
    padding-block: 6px 8px;
    isolation: isolate;
  }
  /* Extend the card into the gutter. Every distance keeps the same right edge. */
  .planned::after {
    content: '';
    position: absolute;
    inset: 6px calc(-1 * var(--inset)) 8px calc(26px - var(--inset));
    z-index: -1;
    border-radius: 12px;
    background: color-mix(in srgb, var(--tint) 62%, transparent);
  }
  .break-total {
    display: flex;
    align-items: center;
    gap: 7px;
    margin-inline: calc(26px - var(--inset)) calc(-1 * var(--inset));
    padding: 8px var(--inset);
    border-radius: 12px 12px 0 0;
    color: var(--blue);
    font-size: var(--text-sm);
    font-weight: 620;
  }
  .break-total b {
    margin-left: auto;
    white-space: nowrap;
  }
  h3 {
    margin: 8px 0;
    border-top: 1px solid var(--line);
    padding-top: 16px;
    color: var(--muted);
    font-size: var(--text-sm);
    font-weight: 600;
  }
  ul {
    list-style: none;
    padding: 0;
    margin: 0;
    line-height: 1.28;
  }
</style>
