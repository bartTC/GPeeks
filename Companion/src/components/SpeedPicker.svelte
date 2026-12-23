<!--
@component
Preview the finish, remaining breaks and next waypoint at a new moving
average. Only applying the speed changes the ride.
-->
<script lang="ts">
  import { settings } from '../state/settings.svelte.ts';
  import { integer, decimalSeparator } from '../lib/numbers.ts';
  import { shortDuration } from '../lib/time.ts';
  import NumberWheel from './NumberWheel.svelte';
  import { bottomSheet } from './bottomSheet.ts';

  import type { Timing } from '../lib/forecast.ts';
  /** Remaining break time in seconds and the arrivals affected by a speed change. */
  type Preview = {
    finish: Timing;
    breaks: number;
    next: { name: string; timing: Timing } | null;
  };
  /** Preview speeds in km/h against the current ride and commit only on Apply. */
  type Context = {
    project: (speed?: number) => Preview | null;
    time: (seconds: number) => string;
    apply: (speed: number) => void;
  };

  let sheet: HTMLDialogElement;
  let context = $state.raw<Context>();
  let whole = $state(0);
  let tenths = $state(0);
  const units = $derived(settings.units);
  let original = $state<number | null>(null);
  const max = $derived(units.speedTenths(99.9));
  const maxWhole = $derived(Math.floor(max / 10));
  const maxTenths = $derived(whole === maxWhole ? max % 10 : 9);
  const speed = $derived(units.speedKmh(whole * 10 + tenths, original));

  function setWhole(value: number) {
    whole = value;
    tenths = Math.min(tenths, maxTenths);
  }
  const result = $derived(speed ? context?.project(speed) : null);
  const before = $derived(context?.project());
  const delta = $derived(
    result && before
      ? Math.round((result.finish.elapsed - before.finish.elapsed) / 60)
      : 0
  );

  /**
   * Start the wheels at the ride average, or preview 25 km/h when none is
   * available. Only `apply` sets the chosen speed on the ride.
   */
  export function open(current: number | null, options: Context) {
    original = current;
    const initial = units.speedTenths(current ?? 25);
    whole = Math.floor(initial / 10);
    tenths = initial % 10;
    context = options;
    sheet.showModal();
  }

  function show(row: Timing) {
    return row.arrival == null
      ? shortDuration(row.elapsed)
      : context?.time(row.arrival);
  }
  function submit(event: SubmitEvent) {
    event.preventDefault();
    if (!result) return;
    sheet.close();
    context?.apply(speed);
  }
</script>

{#snippet point(name: string, row: Timing, finish: boolean)}
  <span class="stop">
    <span class="pin" aria-hidden="true">
      <svg viewBox="0 0 24 24">
        <path
          d={
            finish
              ? 'M5 21V4c5-4 9 4 15 0v10c-6 4-10-4-15 0'
              : 'm3 10 18-7-7 18-2-9z'
          }
        />
      </svg>
    </span>
    <span class="times">
      <span class="arrival">
        <span class="name" title={name}>{name}</span>
        <b id={finish ? 'speed-finish' : 'speed-next'}>{show(row)}</b>
      </span>
      {#if row.cutoff != null && row.margin != null}
        <span class="deadline">
          <span class="cutoff">Cut-off {context?.time(row.cutoff)}</span>
          <span class={['margin', row.state]}>
            {shortDuration(Math.abs(row.margin))}
            {row.margin < 0 ? 'late' : 'margin'}
          </span>
        </span>
      {:else if finish && before}
        <span id="speed-delta">{
          delta
            ? integer(Math.abs(delta)) +
              ' min ' +
              (delta > 0 ? 'later' : 'earlier')
            : ''
        }</span>
      {/if}
    </span>
  </span>
{/snippet}

<dialog
  id="speed-sheet"
  class="map-sheet detail-sheet"
  {@attach bottomSheet}
  aria-labelledby="speed-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="speed-heading">Set average speed</h2>
    <button class="round" aria-label="Close speed" data-dismiss>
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
  <form class="sheet" onsubmit={submit}>
    <div class="speed-picker">
      <NumberWheel
        id="speed-whole"
        label={'Whole ' + units.speedUnit}
        max={maxWhole}
        bind:value={() => whole, setWhole}
      />
      <span id="speed-decimal" aria-hidden="true">{decimalSeparator}</span>
      <NumberWheel
        id="speed-tenths"
        label="Tenths"
        max={maxTenths}
        bind:value={tenths}
      />
      <span class="speed-unit" aria-hidden="true">{units.speedUnit}</span>
    </div>
    <output id="speed-forecast" aria-atomic="true">
      {#if result}
        {@render point('Finish', result.finish, true)}
        {#if result.breaks > 0}
          <span class="stop">
            <span class="pin clock" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <circle cx="12" cy="12" r="9" />
                <path d="M12 7v5l3 2" />
              </svg>
            </span>
            <span class="break-total">
              Total planned breaks
              <b id="speed-stops">{shortDuration(result.breaks)}</b>
            </span>
          </span>
        {/if}
        {#if result.next}
          {@render point(result.next.name, result.next.timing, false)}
        {/if}
      {:else}
        Choose your average speed.
      {/if}
    </output>
    <button type="submit" class="primary capsule" disabled={!result}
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
    border-radius: 999px;
  }
  #speed-decimal {
    position: absolute;
    pointer-events: none;
  }
  .speed-unit {
    position: absolute;
    left: calc(50% + 3.125rem);
    color: var(--muted);
    font-size: var(--text-base);
    pointer-events: none;
  }
  #speed-forecast {
    --tint: light-dark(#edf6ff, #132a41);
    display: block;
    font-size: var(--text-base);
    font-variant-numeric: tabular-nums;
    line-height: 1.35;
  }
  .stop {
    display: grid;
    grid-template-columns: 26px minmax(0, 1fr);
    gap: 10px;
    position: relative;
  }
  .stop:not(:last-child) {
    padding-bottom: 15px;
  }
  .stop:not(:last-child)::before {
    content: '';
    position: absolute;
    top: 13px;
    bottom: -13px;
    left: 12px;
    width: 2px;
    background: var(--line);
  }
  .pin {
    position: relative;
    display: grid;
    place-items: center;
    width: 26px;
    height: 26px;
    border-radius: 50%;
    color: var(--paper);
    background: var(--blue);
  }
  .pin svg {
    width: 16px;
    height: 16px;
    fill: none;
    stroke: currentColor;
    stroke-width: 2;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
  .clock {
    align-self: center;
    background: var(--tint);
    color: color-mix(in srgb, var(--blue) 45%, var(--ink));
  }
  .arrival,
  .deadline,
  .break-total {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: 4px 8px;
  }
  .arrival {
    font-weight: 600;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .arrival b {
    font-size: var(--text-lg);
    font-weight: 620;
    white-space: nowrap;
  }
  .deadline,
  #speed-delta {
    color: var(--muted);
    font-size: var(--text-sm);
    margin-top: 3px;
  }
  .times {
    container-type: inline-size;
  }
  .deadline {
    flex-wrap: wrap;
  }
  /* Reserve the second line before changing speed can move the wheels. */
  @container (max-width: 17.5rem) {
    .deadline {
      flex-direction: column;
    }
  }
  .margin {
    margin-left: auto;
    font-weight: 620;
  }
  .ok {
    color: var(--green);
  }
  .tight {
    color: var(--orange);
  }
  .late {
    background: light-dark(#ffae54, #ffaf68);
    color: #381b00;
    border-radius: 14px;
    padding-inline: 8px;
  }
  .break-total {
    align-items: center;
    font-size: var(--text-sm);
    font-weight: 560;
    padding: 10px 12px;
    border-radius: 12px;
  }
  .break-total b {
    white-space: nowrap;
    font-weight: 620;
  }
  #speed-delta {
    display: block;
    /* Keep the wheels still when the time difference appears. */
    min-height: 1.35em;
    text-align: right;
  }
  @media (max-width: 360px) {
    .break-total {
      padding-inline: 8px;
    }
  }
  @media (max-height: 720px) {
    #speed-sheet {
      max-height: calc(100dvh - 48px);
    }
    .speed-picker {
      margin-block: 4px;
    }
    .stop:not(:last-child) {
      padding-bottom: 10px;
    }
    .primary {
      margin-top: 10px;
    }
    .sheet {
      padding-bottom: max(16px, env(safe-area-inset-bottom));
    }
  }
</style>
