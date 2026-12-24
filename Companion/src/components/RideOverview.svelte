<!--
@component
The live route and time left to the finish, opened from the timeline arrow.
The profile and remaining climb only need computing while the sheet is open.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import type { RideSession } from '../lib/forecast.ts';
  import { sectionStats } from '../lib/track.ts';
  import { integer } from '../lib/numbers.ts';
  import { timeline } from '../state/timeline.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { bottomSheet } from './bottomSheet.ts';
  import ElevationProfile from './ElevationProfile.svelte';
  import RideSettings from './RideSettings.svelte';

  let { session, onclose }: { session: RideSession; onclose: () => void } =
    $props();
  let sheet: HTMLDialogElement;
  const ride = $derived(session.ride);
  const units = $derived(settings.units);
  const sport = $derived(ride.settings?.sport ?? 'cycling');
  const rate = $derived(session.estimate && ride.settings?.pauseMinutes);
  const left = $derived(
    sectionStats(ride.points, timeline.covered, ride.totalDistance)
  );
  const minutes = $derived(timeline.minutes);
  onMount(() => sheet.showModal());
</script>

{#snippet part(label: string, sign: string, value: number, perHour?: number)}
  {const hours = $derived(Math.floor(value / 60))}
  <tr>
    <th scope="row"
      >{label}{#if perHour}<span>{' · '}{perHour} min/h</span>{/if}</th>
    <td class="operator" colspan={hours ? 1 : 2}>{sign}</td>
    {#if hours}<td>{integer(hours)} h</td>{/if}
    <td>{hours ? String(value % 60).padStart(2, '0') : value} min</td>
  </tr>
{/snippet}

<dialog
  class="map-sheet detail-sheet"
  {@attach bottomSheet}
  bind:this={sheet}
  aria-labelledby="overview-title"
  {onclose}
>
  <header>
    <div>
      <h2 id="overview-title">{session.activity} overview</h2>
      <p
        >{ride.name || ride.filename} ·
        {sport[0].toUpperCase() + sport.slice(1)}</p
      >
    </div>
    <button class="round" aria-label="Close overview" data-dismiss>
      <svg
        viewBox="0 0 24 24"
        width="20"
        height="20"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
        aria-hidden="true"
      >
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  <div class="sheet">
    <div class="progress">
      <strong
        >{units.distance(timeline.covered)} {units.distanceUnit} covered</strong
      >
      <span
        >{integer((100 * timeline.covered) / ride.totalDistance)}% of
        {units.distance(ride.totalDistance)} {units.distanceUnit}</span
      >
    </div>
    <ElevationProfile {ride} covered={timeline.covered} />
    <dl>
      <div>
        {#if timeline.done}
          <dt>Arrival</dt>
        {:else}
          <dt title="Estimated arrival at the finish">ETA</dt>
        {/if}
        <dd class={['eta', { extended: timeline.eta.length > 5 }]}>{
          timeline.eta || '–'
        }</dd>
      </div>
      <div>
        <dt>Distance left</dt>
        <dd
          >{units.distance(left.distance)}
          <small>{units.distanceUnit}</small></dd
        >
      </div>
      <div>
        <dt>Ascent left</dt>
        <dd>{#if left.hasElevation}{units.height(left.ascent)}
            <small>{units.shortUnit}</small>{:else}–{/if}</dd>
      </div>
    </dl>
    {#if minutes}
      <table aria-label="Time remaining to the finish">
        <tbody>
          {@render part('Moving time', '', minutes.moving)}
          {#if rate}{@render part(
              'Stop allowance',
              '+',
              minutes.allowance,
              rate
            )}{/if}
          {#if minutes.breaks}{@render part(
              'Upcoming planned breaks',
              '+',
              minutes.breaks
            )}{/if}
        </tbody>
        <tfoot>{@render part('Time remaining', '=', minutes.total)}</tfoot>
      </table>
    {:else if !timeline.done}
      <p
        >Set average {sport === 'running' ? 'pace' : 'speed'} on the timeline to
        see the time remaining.</p
      >
    {/if}
    <RideSettings {session} />
  </div>
</dialog>

<style>
  dialog {
    max-height: calc(100dvh - max(24px, env(safe-area-inset-top)));
    font-variant-numeric: tabular-nums;
  }
  header div {
    min-width: 0;
  }
  header p {
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
    margin-top: 3px;
  }
  .sheet {
    padding-top: 20px;
    padding-bottom: max(8px, env(safe-area-inset-bottom));
  }
  p,
  .progress,
  dt,
  th span,
  .operator {
    color: var(--muted);
  }
  p,
  .progress,
  table {
    font-size: var(--text-sm);
    letter-spacing: -0.015em;
  }
  .sheet p {
    margin-block: 16px;
  }
  .progress {
    display: flex;
    justify-content: space-between;
    gap: 6px;
    font-weight: 550;
  }
  .progress span {
    text-align: right;
  }
  strong,
  .eta {
    color: var(--blue);
    font-weight: 660;
  }
  dl {
    display: grid;
    grid-template-columns: 28% 39% 33%;
    text-align: center;
    margin: 19px 0 0;
    padding-bottom: 19px;
    border-bottom: 1px solid var(--line);
  }
  dl div:first-child {
    padding-right: 10%;
  }
  dl div + div {
    border-left: 1px solid var(--line);
  }
  dl div:last-child {
    padding-left: 8%;
  }
  dt {
    font-size: var(--text-sm);
    font-weight: 550;
  }
  dd {
    font-size: clamp(1.25rem, 6.7vw, var(--text-2xl));
    font-weight: 660;
    letter-spacing: -0.043em;
    margin: 5px 0 0;
    line-height: 1.15;
  }
  dd.extended {
    font-size: clamp(1rem, 4.7vw, var(--text-lg));
  }
  small {
    font-size: 0.65em;
    letter-spacing: -0.02em;
  }
  table {
    border-spacing: 0;
    width: 100%;
    margin: 11px 0 15px;
  }
  th,
  td {
    padding: 5px 0;
    vertical-align: baseline;
    line-height: 1.35;
  }
  th {
    text-align: left;
    font-weight: 425;
  }
  td,
  th span {
    white-space: nowrap;
  }
  td {
    text-align: right;
    font-weight: 575;
    width: 1%;
    padding-left: 0.7em;
  }
  td.operator {
    padding-right: 0.55em;
  }
  .operator + td {
    padding-left: 0;
  }
  td.operator[colspan='2'] {
    padding-right: 0.3em;
  }
  tbody tr:last-child > * {
    padding-bottom: 15px;
  }
  tfoot tr > * {
    border-top: 1px solid var(--line);
    padding-top: 14px;
    padding-bottom: 0;
    font-weight: 660;
    color: var(--ink);
  }
  tfoot th {
    font-size: var(--text-base);
    letter-spacing: -0.025em;
  }
  @media (max-width: 365px) {
    table,
    dt,
    .progress {
      font-size: var(--text-xs);
    }
    td {
      padding-left: 0.45em;
    }
  }
</style>
