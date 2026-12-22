<!--
@component
The sheet for setting the moving average. It shows what the speed means for
the next waypoint and the finish, and how much earlier or later that is, and
applies it from the rider's position on.
-->
<script lang="ts">
  import { integer, speedText } from '../lib/numbers.ts';
  import { duration } from '../lib/time.ts';
  import NumberWheel from './NumberWheel.svelte';

  import type { Timing, Forecast } from '../lib/forecast.ts';
  type Context = {
    project: (speed?: number) => Forecast | null;
    time: (seconds: number) => string;
    apply: (speed: number) => void;
  };

  let sheet: HTMLDialogElement;
  let context = $state.raw<Context>();
  let whole = $state(0);
  let tenths = $state(0);
  const speed = $derived(whole + tenths / 10);
  const result = $derived(speed ? context?.project(speed) : null);
  const before = $derived(context?.project());
  const delta = $derived(
    result && before
      ? Math.round((result.finish.elapsed - before.finish.elapsed) / 60)
      : 0
  );

  /**
   * Opens the sheet at the current speed, rounded to half a km/h. `project`
   * gives the forecast at a speed, and `apply` sets the chosen one.
   */
  export function open(current: number, options: Context) {
    const initial = Math.min(
      99.5,
      Math.max(0.5, Math.round((current || 25) * 2) / 2)
    );
    whole = Math.floor(initial);
    tenths = (initial % 1) * 10;
    context = options;
    sheet.showModal();
  }

  function show(row: Timing) {
    return row.arrival == null
      ? duration(row.elapsed)
      : context?.time(row.arrival);
  }
  function submit(event: SubmitEvent) {
    event.preventDefault();
    if (!result) return;
    sheet.close();
    context?.apply(speed);
  }
</script>

<dialog
  id="speed-sheet"
  aria-labelledby="speed-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="speed-heading">Average speed</h2>
    <button class="round" aria-label="Close speed" onclick={() => sheet.close()}
      >✕</button
    >
  </header>
  <form class="sheet" onsubmit={submit}>
    <p>Use the moving average from your bike computer.</p>
    <div class="speed-picker">
      <NumberWheel
        id="speed-whole"
        label="Whole km/h"
        max={99}
        bind:value={whole}
      />
      <span id="speed-decimal" aria-hidden="true">{
        speedText(1.5).slice(1, -1)
      }</span>
      <NumberWheel
        id="speed-tenths"
        label="Tenths"
        max={5}
        step={5}
        bind:value={tenths}
      />
      <span class="speed-unit" aria-hidden="true">km/h</span>
    </div>
    <output aria-atomic="true">
      {#if result}
        <span id="speed-forecast">
          <span>Next waypoint <b id="speed-next">{show(result.next)}</b></span>
          <span
            >Planned stops
            <b id="speed-stops">{
              duration(result.finish.stops + result.wait)
            }</b></span
          >
          <span>Finish <b id="speed-finish">{show(result.finish)}</b></span>
          <span id="speed-delta">{
            delta
              ? integer(Math.abs(delta)) +
                ' min ' +
                (delta > 0 ? 'later' : 'earlier')
              : ''
          }</span>
        </span>
      {:else}
        <span id="speed-error">Choose at least {speedText(0.5)} km/h.</span>
      {/if}
    </output>
    <button type="submit" class="primary" disabled={!result}
      >Apply from here</button
    >
  </form>
</dialog>

<style>
  .speed-picker {
    margin-block: 0.75rem;
  }
  .primary {
    display: block;
  }
  #speed-sheet p {
    font-size: 1.125rem;
    text-wrap: balance;
  }
  #speed-decimal {
    position: absolute;
    pointer-events: none;
  }
  .speed-unit {
    position: absolute;
    left: calc(50% + 3.125rem);
    color: var(--muted);
    font-size: 1.125rem;
    pointer-events: none;
  }
  #speed-sheet output {
    display: block;
    font-size: 1.125rem;
    font-variant-numeric: tabular-nums;
    /* Reserve the time difference row so dragging never moves the wheels. */
    line-height: 1.35;
    min-height: 7.2em;
  }
  #speed-forecast > span:not(#speed-delta) {
    display: flex;
    flex-wrap: wrap;
    align-items: baseline;
    justify-content: space-between;
    column-gap: 8px;
    padding-block: 4px;
  }
  #speed-forecast b {
    margin-left: auto;
    font-size: 1.25rem;
    font-weight: 620;
  }
  #speed-delta {
    display: block;
    text-align: right;
    color: var(--muted);
    font-size: 1.0625rem;
  }
</style>
